import Foundation

// MARK: - 電腦判定的難度（開局卡片顯示用，不影響排行）

/// 一局的電腦難度（普通模式）
struct RoundDifficulty: Equatable {
    /// 難度點數 = 判斷量（題目越大、需要判斷的選擇越多，點數越高）
    let points: Double
    /// 電腦預估要花幾個單位（1 單位 = 邊長 × 板塊數 秒）
    let units: Double
    let gridSize: Int
    let pieceCount: Int

    var expectedSeconds: Double { units * Double(gridSize * pieceCount) }

    var stars: Int {
        PuzzleDifficulty.stars(averageSeconds: expectedSeconds, gridSize: gridSize, pieceCount: pieceCount)
    }

    /// pieces：每塊在正解裡佔的格子 index（r × n + c）。純計算，可以在背景執行緒呼叫。
    nonisolated static func compute(gridSize n: Int, pieces: [[Int]]) -> (points: Double, units: Double) {
        let result = StructureAnalyzer.analyze(gridSize: n, pieces: pieces)
        return (result.load, result.units)
    }
}

enum PuzzleDifficulty {
    /// 單位 = 方格邊長 × 板塊數（秒）。門檻來自 GameConfig.starThresholds（可遠端調整），預設：
    /// 預估秒數 ≤ 1 單位：1 顆星；≤ 1.5：2 顆；≤ 2.5：3 顆；≤ 4.5：4 顆；其餘 5 顆。
    static func stars(averageSeconds: Double?, gridSize: Int, pieceCount: Int) -> Int {
        guard let average = averageSeconds else { return 3 }   // 沒有資料時先當中等
        let unit = Double(gridSize * pieceCount)
        let thresholds = GameConfigStore.current.starThresholds.map { $0 * unit }
        for (i, limit) in thresholds.enumerated() where average <= limit {
            return i + 1
        }
        return 5
    }

    static func starText(_ stars: Int) -> String {
        let n = min(max(stars, 1), 5)
        return String(repeating: "★", count: n) + String(repeating: "☆", count: 5 - n)
    }
}

// MARK: - 時間文字

enum TimeText {
    /// 例：0:42.3、12:05.0；超過 1 小時：1:02:05
    static func format(ms: Int) -> String {
        let tenths = max(0, ms) / 100
        let totalSeconds = tenths / 10
        if totalSeconds >= 3600 {
            return String(format: "%d:%02d:%02d", totalSeconds / 3600, (totalSeconds / 60) % 60, totalSeconds % 60)
        }
        return String(format: "%d:%02d.%d", totalSeconds / 60, totalSeconds % 60, tenths % 10)
    }
}

// MARK: - 排行榜

/// 一次正規遊戲（普通模式）的成績：過了幾關、這幾關的總時間、總共用了幾次提示。
/// 排行只看一個數字 rankScore：
/// - 過的關越多越前面
/// - 全破的：提示用得越少越前面，提示一樣再比總時間
/// - 沒全破的：關數一樣比時間（不看提示）
/// 全破的顯示總時間與提示次數，沒全破的顯示「過到第幾關」。
struct RunResult: Codable, Equatable {
    var levelsCleared: Int
    var totalMs: Int
    /// 這組關卡一共幾關（全破 = levelsCleared >= levelCount）
    var levelCount: Int
    /// 這次遊戲總共用了幾次提示（免費 + 看廣告）
    var hintsUsed: Int

    init(levelsCleared: Int, totalMs: Int, levelCount: Int, hintsUsed: Int) {
        self.levelsCleared = levelsCleared
        self.totalMs = totalMs
        self.levelCount = levelCount
        self.hintsUsed = hintsUsed
    }

    var isComplete: Bool { levelsCleared >= levelCount }

    /// 時間（毫秒，最多 10^10 − 1 ≈ 115 天）的位數
    static let timeWeight = 10_000_000_000
    /// 提示次數（最多 999 次）的位數
    static let hintWeight = 1_000 * timeWeight
    static let maxHints = 999

    /// 關數 × 10^13 −（全破才扣：提示次數 × 10^10）− 總時間。越大越前面；Firestore 用這個欄位排序。
    /// Firestore 安全規則用同一個公式檢查（FIREBASE_SETUP.md）
    var rankScore: Int {
        let time = min(max(totalMs, 1), Self.timeWeight - 1)
        let hints = isComplete ? min(max(hintsUsed, 0), Self.maxHints) : 0
        return levelsCleared * Self.hintWeight - hints * Self.timeWeight - time
    }

    func isBetter(than other: RunResult?) -> Bool {
        guard let other else { return true }
        return rankScore > other.rankScore
    }

    /// 排行榜上顯示的成績：全破 → 總時間＋提示次數；沒全破 → 過到第幾關
    var displayText: String {
        isComplete
            ? L("%@ · 💡 %lld 次", TimeText.format(ms: totalMs), hintsUsed)
            : L("過到第 %lld 關", levelsCleared)
    }
}

extension RunResult {
    // 沒有 hintsUsed 的資料（不會出現在新版排行榜，保險起見當 0）
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        levelsCleared = try c.decode(Int.self, forKey: .levelsCleared)
        totalMs = try c.decode(Int.self, forKey: .totalMs)
        levelCount = try c.decode(Int.self, forKey: .levelCount)
        hintsUsed = try c.decodeIfPresent(Int.self, forKey: .hintsUsed) ?? 0
    }
}

/// 排行榜上的一筆（每個玩家只留最佳成績）
struct TimeRankEntry: Identifiable, Equatable {
    let id: String          // playerID（uid）
    let nickname: String
    let result: RunResult
}

/// 排行榜畫面記住上次看的關卡
enum RankingPreferences {
    private static let levelKey = "SquarePuzzle.ranking.lastLevelID"

    static var lastLevelID: String? {
        get { UserDefaults.standard.string(forKey: levelKey) }
        set { UserDefaults.standard.set(newValue, forKey: levelKey) }
    }
}

// MARK: - 排行榜版本（關卡組 + 計分規則）

/// 排行榜版本：關卡組與計分規則合在一起。任何一項改了，就是一個全新的排行榜；
/// 手機裡舊版本的成績、玩到一半的正規遊戲都不再沿用，也不會上傳。
enum RankingVersion {
    /// 計分算法改版時手動 +1（程式裡的公式改了，遠端設定看不出來）
    /// 2：提示懲罰改成「補到懲罰時間為止」、單局排行只收正規遊戲
    /// 3：正規遊戲改成闖關制（提示共 3 次、每關 1 次、升級方格 +1、放棄或超過 15 分鐘就結束）；
    ///    排行改成「全破比總時間、沒全破比過到第幾關」，拿掉單局排行
    /// 4：取消 15 分鐘上限；免費提示用完可以看廣告拿（每關仍 1 次）；全破先比提示總數、再比總時間
    static let scoringRevision = 4

    /// 例：s4~5x4-6_6x6-8_…~h5p2m2_6p3m2_…~c33.3333-50~g10~r3+1
    static let current: String = {
        let config = GameConfigStore.current
        func number(_ value: Double) -> String { String(format: "%g", value) }
        let hints = LevelCatalog.stages.map { stage -> String in
            let rule = config.hintRule(gridSize: stage.gridSize)
            return "\(stage.gridSize)p\(number(rule.penaltyMinutes))m\(rule.minPieces)"
        }.joined(separator: "_")
        return "s\(scoringRevision)~\(LevelCatalog.rankingSetID)~h\(hints)"
            + "~c\(number(config.hintCellsMin * 100))-\(number(config.hintCellsMax * 100))"
            + "~g\(number(config.giveUpMinutes))"
            + "~r\(CampaignRules.startingHints)+\(CampaignRules.hintsPerNewStage)"
    }()
}

// MARK: - 自己的最佳成績（上傳排行榜用）

struct PersonalBests: Codable {
    /// 這些成績屬於哪個排行榜版本（不是目前版本就整份作廢）
    var version: String = ""
    /// 正規遊戲（普通模式）最好的一次（比法見 RunResult.rankScore）
    var run: RunResult?
    /// 還沒上傳成功
    var pendingRun = false
}

/// 自己的最佳成績：存在手機裡，刷新時上傳到 Firebase（只上傳普通模式的正規遊戲）
final class TimeRankingStore {
    static let shared = TimeRankingStore()
    /// v3：闖關制（過到第幾關／全破總時間）。v1、v2（單局、全部時間排行）的成績一律不用、不上傳
    private static let saveKey = "SquarePuzzle.personalBests.v3"
    private static let legacyKeys = ["SquarePuzzle.personalBests.v1", "SquarePuzzle.personalBests.v2"]

    private(set) var bests: PersonalBests
    private var isSyncing = false

    private init() {
        Self.legacyKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        if let data = UserDefaults.standard.data(forKey: Self.saveKey),
           let saved = try? JSONDecoder().decode(PersonalBests.self, from: data),
           saved.version == RankingVersion.current {
            bests = saved
        } else {
            // 沒有紀錄，或關卡／計分規則改了：從新的排行榜重新開始，舊成績不上傳
            bests = PersonalBests(version: RankingVersion.current)
            save()
        }
    }

    /// 記錄這次正規遊戲目前的成績（每過一關就記一次，中途離開也有成績）；回傳之前的最佳與這次是否刷新
    @discardableResult
    func recordRun(levelsCleared: Int, totalMs: Int, hintsUsed: Int) -> (previous: RunResult?, isNewBest: Bool) {
        let previous = bests.run
        guard levelsCleared > 0 else { return (previous, false) }
        let result = RunResult(levelsCleared: levelsCleared, totalMs: totalMs,
                               levelCount: LevelCatalog.levels.count, hintsUsed: hintsUsed)
        guard result.isBetter(than: previous) else { return (previous, false) }
        bests.run = result
        bests.pendingRun = true
        save()
        Task { await sync() }
        return (previous, true)
    }

    /// 上傳沒傳成功的成績（沒網路或沒登入時略過，下次再傳）
    func sync() async {
        guard !isSyncing, bests.pendingRun, let service = Services.ranking else { return }
        isSyncing = true
        defer { isSyncing = false }
        guard let playerID = await PlayerIdentity.currentID() else { return }
        let nickname = PlayerProfile.nickname(for: playerID)

        guard let run = bests.run else {
            bests.pendingRun = false
            save()
            return
        }
        if await service.uploadRun(run, version: RankingVersion.current, nickname: nickname, playerID: playerID),
           bests.run == run {   // 上傳途中又刷新了就留著，下次再傳新的
            bests.pendingRun = false
        }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(bests) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }
}

// MARK: - 其他遊戲（Match3、寶石旋轉）的分數排行

/// 排行榜裡可以選的遊戲
enum RankingGame: String, CaseIterable, Identifiable {
    case animal
    case match3
    case gemSpin

    var id: String { rawValue }

    var title: String {
        switch self {
        case .animal: return L("動物拼拼")
        case .match3: return L("動物消消")
        case .gemSpin: return L("動物轉轉")
        }
    }
}

/// 分數排行榜（每個玩家只留最高分，分數越高越前面）。
/// rawValue 就是 Firestore 的 board id：計分規則改了就換一個新的 id（例如 -v2），舊成績不再比較。
enum ScoreBoard: String, CaseIterable, Identifiable {
    /// v2：動物頭貼、尋找一局 3 次（v1 尋找不限次數，分數不能比）
    case match3 = "match3-v2"
    /// v4：動物 12 種、3 圈、兩隻相鄰消除、每種收集 1 + 關卡數（普通模式才計分）。
    /// v1 彩色珠子、v2 4 圈 10 種起三隻消除、v3 15 種（之前的規則），分數不能比
    case gemSpinSingle = "gemspin-single-v4"
    /// v4：動物、4 圈、10 種起每 3 關 +1、三隻相連消除。
    /// v1 彩色珠子、v2 兩隻相連、v3 5 圈 15 種（都是之前的規則），分數不能比
    case gemSpinAlternating = "gemspin-alternating-v4"

    var id: String { rawValue }

    /// 寶石旋轉開放的模式（目前只有單軌；交錯軌道先不開放，排行榜也不顯示）
    static let gemSpinBoards: [ScoreBoard] = [.gemSpinSingle]

    var title: String {
        switch self {
        case .match3: return L("動物消消")
        case .gemSpinSingle: return L("單軌模式")
        case .gemSpinAlternating: return L("交錯軌道模式")
        }
    }
}

/// 分數排行榜上的一筆
struct ScoreRankEntry: Identifiable, Equatable {
    let id: String          // playerID（uid）
    let nickname: String
    let score: Int
}

extension RankingPreferences {
    private static let gameKey = "SquarePuzzle.ranking.lastGame"
    private static let gemSpinBoardKey = "SquarePuzzle.ranking.lastGemSpinBoard"

    /// 排行榜上次看的遊戲
    static var lastGame: RankingGame? {
        get { UserDefaults.standard.string(forKey: gameKey).flatMap(RankingGame.init(rawValue:)) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: gameKey) }
    }

    /// 排行榜上次看的寶石旋轉模式
    static var lastGemSpinBoard: ScoreBoard? {
        get { UserDefaults.standard.string(forKey: gemSpinBoardKey).flatMap(ScoreBoard.init(rawValue:)) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: gemSpinBoardKey) }
    }
}

/// 自己在各分數排行榜的最高分
struct ScoreBests: Codable {
    /// board id → 最高分
    var best: [String: Int] = [:]
    /// 還沒上傳成功的 board id
    var pending: Set<String> = []
}

/// 自己的最高分：存在手機裡，刷新時上傳到 Firebase
final class ScoreRankingStore {
    static let shared = ScoreRankingStore()
    private static let saveKey = "SquarePuzzle.arcadeBests.v1"

    private(set) var bests: ScoreBests
    private var isSyncing = false

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.saveKey),
           let saved = try? JSONDecoder().decode(ScoreBests.self, from: data) {
            bests = saved
        } else {
            bests = ScoreBests()
        }
    }

    func best(_ board: ScoreBoard) -> Int? { bests.best[board.rawValue] }

    /// 記錄一局的分數（0 分不記）；回傳是否刷新最高分
    @discardableResult
    func record(_ board: ScoreBoard, score: Int) -> Bool {
        guard score > 0 else { return false }
        let previous = bests.best[board.rawValue]
        guard previous.map({ score > $0 }) ?? true else { return false }
        bests.best[board.rawValue] = score
        bests.pending.insert(board.rawValue)
        save()
        Task { await sync() }
        return true
    }

    /// 上傳沒傳成功的成績（沒網路或沒登入時略過，下次再傳）
    func sync() async {
        guard !isSyncing, !bests.pending.isEmpty, let service = Services.scoreRanking else { return }
        isSyncing = true
        defer { isSyncing = false }
        guard let playerID = await PlayerIdentity.currentID() else { return }
        let nickname = PlayerProfile.nickname(for: playerID)

        for id in bests.pending.sorted() {
            guard let board = ScoreBoard(rawValue: id), let score = bests.best[id] else {
                bests.pending.remove(id)
                continue
            }
            if await service.uploadScore(board: board, score: score, nickname: nickname, playerID: playerID),
               bests.best[id] == score {   // 上傳途中又刷新了就留著，下次再傳新的
                bests.pending.remove(id)
            }
        }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(bests) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }
}
