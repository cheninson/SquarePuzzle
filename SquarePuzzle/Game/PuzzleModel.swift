import Foundation

enum PieceShape {
    /// 平移到左上角從 (0,0) 開始。
    static func normalized(_ cells: [Cell]) -> [Cell] {
        let minC = cells.map(\.c).min() ?? 0
        let minR = cells.map(\.r).min() ?? 0
        return cells.map { Cell(c: $0.c - minC, r: $0.r - minR) }
    }

    /// 順時針旋轉 90°（r 向下的座標系：右 → 下）。
    static func rotatedCW(_ cells: [Cell]) -> [Cell] {
        normalized(cells.map { Cell(c: -$0.r, r: $0.c) })
    }

    /// 旋轉不變的標準形：四個方向中排序後最小的那個。兩塊形狀「一樣」⇔ 標準形相同。
    static func canonical(_ cells: [Cell]) -> [Cell] {
        var current = normalized(cells)
        var best = sortedCells(current)
        for _ in 0..<3 {
            current = rotatedCW(current)
            let candidate = sortedCells(current)
            if candidate.lexicographicallyPrecedes(best, by: precedes) { best = candidate }
        }
        return best
    }

    private static func sortedCells(_ cells: [Cell]) -> [Cell] { cells.sorted(by: precedes) }
    private static func precedes(_ a: Cell, _ b: Cell) -> Bool { a.r != b.r ? a.r < b.r : a.c < b.c }

    static func rotated(_ cells: [Cell], times: Int) -> [Cell] {
        var result = normalized(cells)
        for _ in 0..<((times % 4) + 4) % 4 { result = rotatedCW(result) }
        return result
    }
}

/// 遊戲模式（難度由低到高）。兩種都從空盤開始，不預排板塊。
/// 內部代號維持 `hard`（排行榜、題庫、存檔路徑都用這個字），畫面上顯示「普通」。
enum GameMode: String, Codable, CaseIterable {
    case easy     // 簡單：板塊保持原本方向、不能旋轉、不計時
    case hard     // 普通（舊名「困難」）：板塊隨機方向、可旋轉、計時

    var title: String {
        switch self {
        case .easy: return L("簡單")
        case .hard: return L("普通")
        }
    }

    /// 舊存檔裡已移除的中間難度 "normal"：過關紀錄併入簡單（只拿來解鎖）
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = raw == GameMode.hard.rawValue ? .hard : .easy
    }

    var allowsRotation: Bool { self != .easy }

    /// 只有普通模式會記錄過關時間、計入排行榜
    var recordsTime: Bool { self != .easy }

    /// 難度說明（設定 alert 用）
    var detail: String {
        switch self {
        case .easy: return L("不列入排行榜")
        case .hard: return ""
        }
    }

    var rank: Int {
        switch self {
        case .easy: return 0
        case .hard: return 1
        }
    }

    /// 選關時，哪些模式的過關紀錄算數：自己以及更難的模式。
    var acceptedClearModes: [GameMode] { GameMode.allCases.filter { $0.rank >= rank } }
}

/// 玩家設定：選過的難度（選過一次之後就不用再選）。
enum GameSettings {
    private static let modeKey = "CubePuzzle.settings.mode"

    static var savedMode: GameMode? {
        // 舊版選過已移除的中間難度 "normal" 的玩家，改成現在的普通（可旋轉）
        get { UserDefaults.standard.string(forKey: modeKey).flatMap { $0 == "normal" ? .hard : GameMode(rawValue: $0) } }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: modeKey) }
    }

    /// 動物大頭：一定會顯示（設定裡的開關已拿掉）
    static var showAnimalFaces: Bool { true }
}

/// 新手教學是否看過（看完或略過就不再顯示；設定裡可以重看）
enum TutorialProgress {
    private static let key = "SquarePuzzle.tutorialDone"

    static var isDone: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// 依「格子數」挑板塊：讓挑中的板塊格子總數接近目標，並落在容許範圍內。
enum CellPicker {
    /// 容許範圍（預設盤面格子數的 1/4 ~ 1/2，來自 GameConfig）
    static var tolerance: ClosedRange<Double> {
        GameConfigStore.current.toleranceMin...GameConfigStore.current.toleranceMax
    }

    /// sizes：各候選板塊的格子數；total：盤面總格數。回傳挑中的候選索引。
    static func pick(sizes: [Int], total: Int, targetFraction: Double, maxCount: Int) -> [Int] {
        guard !sizes.isEmpty, maxCount > 0 else { return [] }
        let low = Int((Double(total) * tolerance.lowerBound).rounded(.up))
        let high = Int((Double(total) * tolerance.upperBound).rounded(.down))
        let target = min(max(Int((Double(total) * targetFraction).rounded()), low), high)

        var best: [Int] = []
        var bestScore = Int.max
        for _ in 0..<300 {
            var chosen: [Int] = []
            var sum = 0
            for i in sizes.indices.shuffled() {
                if chosen.count >= maxCount || sum >= target { break }
                if sum + sizes[i] <= high {
                    chosen.append(i)
                    sum += sizes[i]
                }
            }
            let score = (low...high).contains(sum) ? abs(sum - target) : 1000 + min(abs(sum - low), abs(sum - high))
            if score < bestScore {
                best = chosen
                bestScore = score
                if score == 0 { break }
            }
        }
        if best.isEmpty, let smallest = sizes.indices.min(by: { sizes[$0] < sizes[$1] }) {
            best = [smallest]
        }
        return best
    }
}

/// 一局的提示與成績規則（依方格大小，數值來自 GameConfig.hintRules）
/// - 提示每局只有一次，懲罰：5×5 2 分鐘、6×6 3 分鐘 … 10×10 7 分鐘
/// - 玩超過懲罰時間後才提示：不加時間
/// - 放棄、超過「10 分鐘 + 懲罰」：成績 = 10 分鐘 + 懲罰
struct RoundRules {
    let gridSize: Int
    /// 提示的時間懲罰（秒）
    let penaltySeconds: Double
    /// 一次提示至少標出幾塊
    let minHintPieces: Int
    /// 成績上限（秒）＝ 放棄時間 + 懲罰
    let limitSeconds: Double

    init(gridSize: Int, config: GameConfig = GameConfigStore.current) {
        let rule = config.hintRule(gridSize: gridSize)
        self.gridSize = gridSize
        penaltySeconds = rule.penaltyMinutes * 60
        minHintPieces = rule.minPieces
        limitSeconds = config.giveUpMinutes * 60 + penaltySeconds
    }

    var limitMs: Int { Int((limitSeconds * 1000).rounded()) }

    /// 例：2 分鐘、90 秒
    static func durationText(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return s % 60 == 0 ? L("%lld 分鐘", s / 60) : L("%lld 秒", s)
    }

    var penaltyText: String { Self.durationText(penaltySeconds) }
    var limitText: String { Self.durationText(limitSeconds) }
    var giveUpText: String { Self.durationText(limitSeconds - penaltySeconds) }
}

/// 正規遊戲（普通模式）的闖關規則：
/// - 提示：一開始 3 次免費，整次遊戲共用；每進到更大的方格（例如 5×5 → 6×6）多送 1 次。
///   免費次數用完後可以看廣告拿提示（免廣告玩家直接拿）。不管哪一種，每關最多 1 次、都不加時間，都算進提示總數。
/// - 沒有時間上限；每玩 10 分鐘（這關還沒用過提示時）問一次要不要提示。
/// - 放棄：這次遊戲直接結束，不會進下一關。
/// - 排行榜：全破的先比提示總數（少的在前）再比總時間，沒全破的比過到第幾關、再比時間（RunResult）。
enum CampaignRules {
    static let startingHints = 3
    static let hintsPerNewStage = 1
    /// 每玩這麼久（秒）提醒一次要不要提示
    static let hintReminderSeconds: Double = 10 * 60
}

/// 一局怎麼結束的
enum RoundOutcome: String, Codable {
    case cleared         // 在時間內拼完
    case clearedLate     // 超過上限後才拼完（成績 = 上限）
    case gaveUp          // 放棄（成績 = 上限；正規遊戲普通模式：這次遊戲結束）
    case revealed        // 超時後選「看結果」（成績 = 上限）
    case timedOut        // 舊版正規遊戲：單局超過 15 分鐘就結束（已取消，只留給舊紀錄顯示）

    var isCapped: Bool { self != .cleared }

    var title: String {
        switch self {
        case .cleared: return L("完成")
        case .clearedLate: return L("超時完成")
        case .gaveUp: return L("放棄")
        case .revealed: return L("看結果")
        case .timedOut: return L("超時")
        }
    }
}

/// 挑要提示的板塊：至少 minPieces 塊，格子總數落在盤面的 hintCellsMin ~ hintCellsMax（預設 1/3 ~ 1/2）。
/// 優先挑還沒放對的；剩下的不夠就全部提示。
enum HintPicker {
    /// sizes：各候選板塊的格子數；preferred：是否優先（還沒放對）；回傳挑中的候選索引
    static func pick(sizes: [Int], preferred: [Bool], total: Int, minPieces: Int,
                     config: GameConfig = GameConfigStore.current) -> [Int] {
        guard !sizes.isEmpty else { return [] }
        let low = Int((Double(total) * config.hintCellsMin).rounded(.up))
        let high = max(low, Int((Double(total) * config.hintCellsMax).rounded(.down)))
        let allCells = sizes.reduce(0, +)
        // 剩下的格子不到下限：全部提示
        if allCells <= low { return Array(sizes.indices) }

        let first = sizes.indices.filter { preferred[$0] }
        let rest = sizes.indices.filter { !preferred[$0] }
        var best: [Int] = []
        var bestScore = Int.max
        for _ in 0..<500 {
            var chosen: [Int] = []
            var sum = 0
            for i in first.shuffled() + rest.shuffled() {
                if chosen.count >= minPieces && sum >= low { break }
                if sum + sizes[i] <= high {
                    chosen.append(i)
                    sum += sizes[i]
                }
            }
            let missingPieces = max(0, min(minPieces, sizes.count) - chosen.count)
            let cellsOff = sum < low ? low - sum : (sum > high ? sum - high : 0)
            let solvedUsed = chosen.filter { !preferred[$0] }.count
            let score = missingPieces * 100_000 + cellsOff * 1_000 + solvedUsed * 50 + (sum - low)
            if score < bestScore {
                best = chosen
                bestScore = score
                if missingPieces == 0 && cellsOff == 0 && solvedUsed == 0 && sum == low { break }
            }
        }
        if best.isEmpty, let smallest = sizes.indices.min(by: { sizes[$0] < sizes[$1] }) {
            best = [smallest]
        }
        return best
    }
}

/// 一個關卡的條件：x×x 方格、分成 y 塊。
struct LevelSpec: Hashable, Codable {
    let gridSize: Int
    let pieceCount: Int

    var id: String { "\(gridSize)x\(gridSize)-\(pieceCount)" }
    var maxCellsPerPiece: Int { gridSize * gridSize - 2 * gridSize }

    init(gridSize: Int, pieceCount: Int) {
        self.gridSize = gridSize
        self.pieceCount = pieceCount
    }

    /// 從 id（例如 "7x7-9"）還原
    init?(id: String) {
        let parts = id.split(separator: "-")
        guard parts.count == 2, let pieces = Int(parts[1]),
              let size = parts[0].split(separator: "x").first.flatMap({ Int($0) }) else { return nil }
        self.init(gridSize: size, pieceCount: pieces)
    }

    /// 例：7×7 · 9 塊
    var title: String { L("%lld×%lld · %lld 塊", gridSize, gridSize, pieceCount) }
}

/// 所有關卡（依序）。每過一關板塊 +1，過完該階段最大塊數就進下一階段。
enum LevelCatalog {
    /// 每個階段的板塊數範圍（來自 GameConfig，可遠端調整；啟動時固定）
    static let stages: [(gridSize: Int, pieces: ClosedRange<Int>)] =
        GameConfigStore.current.stages.map { ($0.gridSize, $0.minPieces...$0.maxPieces) }

    /// 各方格大小每塊板塊最少幾格（GameConfig.Stage.minCells；表裡沒有的大小，例如教學關，用預設公式）
    static func minCells(gridSize n: Int) -> Int {
        GameConfigStore.current.stages.first { $0.gridSize == n }?.minCells
            ?? GameConfig.Stage.defaultMinCells(gridSize: n)
    }

    /// 這一關的大板塊規則（換算成格數）；沒有設定或在排除名單裡就是 nil
    static func bigPieceBands(for level: LevelSpec) -> PuzzleGenerator.BigPieceBands? {
        guard let rule = GameConfigStore.current.bigPieceRule,
              !rule.excludedLevels.contains(level.id) else { return nil }
        return PuzzleGenerator.BigPieceBands(rule: rule, gridSize: level.gridSize)
    }

    static let levels: [LevelSpec] = stages.flatMap { stage in
        stage.pieces.map { LevelSpec(gridSize: stage.gridSize, pieceCount: $0) }
    }

    /// 這組關卡的代號，例：5x4-6_6x6-8_7x7-9_8x8-10_9x9-11_10x10-12。
    /// 「全部」排行榜依這個分開：用 Remote Config 改了關卡，就會自動換一個新的排行榜。
    static let rankingSetID: String = stages
        .map { "\($0.gridSize)x\($0.pieces.lowerBound)-\($0.pieces.upperBound)" }
        .joined(separator: "_")

    static func indices(ofStage gridSize: Int) -> [Int] {
        levels.indices.filter { levels[$0].gridSize == gridSize }
    }

    /// 在所屬階段中的第幾關（從 1 開始）與該階段總關數
    static func positionInStage(_ index: Int) -> (number: Int, total: Int) {
        let group = indices(ofStage: levels[index].gridSize)
        return ((group.firstIndex(of: index) ?? 0) + 1, group.count)
    }
}

/// 單次過關的時間紀錄。欄位設計成可以直接上傳排行榜（例如 Firebase）。
/// 建議路徑：leaderboards/{mode}/levels/{levelID}/times/{id}
struct ClearTime: Codable, Hashable, Identifiable {
    let id: UUID
    let mode: GameMode
    let levelID: String
    let gridSize: Int
    let pieceCount: Int
    /// 成績（毫秒，整數方便排序與比較）＝ 實際過關時間 + 提示次數 × 提示懲罰
    let timeMs: Int
    let clearedAt: Date
    /// 這局用了幾次提示（舊紀錄沒有這個欄位）
    var hints: Int? = nil

    func remapped(to mode: GameMode) -> ClearTime {
        ClearTime(id: id, mode: mode, levelID: levelID, gridSize: gridSize,
                  pieceCount: pieceCount, timeMs: timeMs, clearedAt: clearedAt, hints: hints)
    }

    /// 給 Firestore 之類的 key-value 資料庫用
    var uploadPayload: [String: Any] {
        [
            "id": id.uuidString,
            "mode": mode.rawValue,
            "levelID": levelID,
            "gridSize": gridSize,
            "pieceCount": pieceCount,
            "timeMs": timeMs,
            "hints": hints ?? 0,
            "clearedAt": clearedAt.timeIntervalSince1970,
        ]
    }
}

/// 某模式下某一關的過關紀錄（含關卡條件）。
struct ClearRecord: Codable {
    static let historyLimit = 20

    let mode: GameMode
    let gridSize: Int
    let pieceCount: Int
    var clears: Int = 0
    /// 最佳時間（毫秒）；.max 表示還沒有計時的過關紀錄（例如都用了提示）
    var bestTimeMs: Int = .max
    var lastCleared: Date = .distantPast
    /// 最近幾次的過關時間（新的在後面）
    var history: [ClearTime] = []

    var levelID: String { LevelSpec(gridSize: gridSize, pieceCount: pieceCount).id }

    func remapped(to mode: GameMode) -> ClearRecord {
        ClearRecord(mode: mode, gridSize: gridSize, pieceCount: pieceCount, clears: clears,
                    bestTimeMs: bestTimeMs, lastCleared: lastCleared,
                    history: history.map { $0.remapped(to: mode) })
    }
}

/// 過關紀錄：簡單、普通分開儲存（普通的內部代號是 hard）。
/// 選關時，自己或更難模式的過關都算數：
/// - 簡單：簡單／普通過關的關卡，以及它們的下一關
/// - 普通：只算普通過關
struct Progress: Codable {
    private static let saveKey = "CubePuzzle.progress.v3"
    private static let legacyKeyV2 = "CubePuzzle.progress.v2"

    var easy: [String: ClearRecord] = [:]
    /// 已移除的中間難度的舊紀錄（只為了讀舊存檔，載入時併入簡單）
    var normal: [String: ClearRecord] = [:]
    var hard: [String: ClearRecord] = [:]
    /// 舊版排行榜（leaderboards 集合）的待上傳佇列：新版不再使用，只為了讀舊存檔
    private(set) var pendingUploads: [ClearTime] = []

    func record(for level: LevelSpec, mode: GameMode) -> ClearRecord? {
        switch mode {
        case .easy: return easy[level.id]
        case .hard: return hard[level.id]
        }
    }

    func bestTimeMs(for level: LevelSpec, mode: GameMode) -> Int? {
        guard let best = record(for: level, mode: mode)?.bestTimeMs, best != .max else { return nil }
        return best
    }

    /// 這一關在此模式下算不算「已過關」（用來解鎖）
    func countsAsCleared(_ level: LevelSpec, for mode: GameMode) -> Bool {
        mode.acceptedClearModes.contains { record(for: level, mode: $0) != nil }
    }

    /// 這關在此模式沒過，但被更難模式的過關解鎖時，回傳那個模式（取最難的）
    func clearedByHarderMode(_ level: LevelSpec, for mode: GameMode) -> GameMode? {
        mode.acceptedClearModes.filter { $0 != mode && record(for: level, mode: $0) != nil }.last
    }

    func isUnlocked(_ index: Int, mode: GameMode) -> Bool {
        let levels = LevelCatalog.levels
        guard levels.indices.contains(index) else { return false }
        if index == 0 { return true }
        return countsAsCleared(levels[index], for: mode) || countsAsCleared(levels[index - 1], for: mode)
    }

    func unlockedCount(mode: GameMode) -> Int {
        LevelCatalog.levels.indices.filter { isUnlocked($0, mode: mode) }.count
    }

    func clearedCount(mode: GameMode) -> Int {
        LevelCatalog.levels.filter { record(for: $0, mode: mode) != nil }.count
    }

    /// 記錄一次過關。timeMs 為 nil 表示這局不計時（簡單模式、放棄、超時）：只算過關（解鎖下一關），不記時間。
    /// 回傳這次的時間紀錄（不計時則為 nil），以及是否刷新該模式該關的最佳時間。
    @discardableResult
    mutating func recordClear(_ level: LevelSpec, mode: GameMode, timeMs: Int?, hints: Int = 0) -> (time: ClearTime?, isNewBest: Bool) {
        var rec = record(for: level, mode: mode)
            ?? ClearRecord(mode: mode, gridSize: level.gridSize, pieceCount: level.pieceCount)
        rec.clears += 1
        rec.lastCleared = Date()

        var time: ClearTime?
        var isNewBest = false
        if let timeMs {
            let t = ClearTime(id: UUID(), mode: mode, levelID: level.id,
                              gridSize: level.gridSize, pieceCount: level.pieceCount,
                              timeMs: timeMs, clearedAt: rec.lastCleared, hints: hints)
            isNewBest = timeMs < rec.bestTimeMs
            rec.bestTimeMs = min(rec.bestTimeMs, timeMs)
            rec.history.append(t)
            if rec.history.count > ClearRecord.historyLimit {
                rec.history.removeFirst(rec.history.count - ClearRecord.historyLimit)
            }
            time = t
        }

        switch mode {
        case .easy: easy[level.id] = rec
        case .hard: hard[level.id] = rec
        }
        return (time, isNewBest)
    }

    mutating func markUploaded(_ ids: Set<UUID>) {
        pendingUploads.removeAll { ids.contains($0.id) }
    }

    static func load() -> Progress {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: saveKey),
           var p = try? JSONDecoder().decode(Progress.self, from: data) {
            if p.migrateRemovedNormalMode() { p.save() }
            return p
        }
        // 舊版 v2 只有簡單／普通，而當時的「普通」就是現在的「困難」
        if let data = defaults.data(forKey: legacyKeyV2),
           let old = try? JSONDecoder().decode(LegacyV2.self, from: data) {
            var p = Progress()
            p.easy = old.easy
            p.hard = old.normal.mapValues { $0.remapped(to: .hard) }
            // 簡單模式不計時，所以舊版待上傳的成績都是當時的「普通」＝現在的普通（hard）
            p.pendingUploads = old.pendingUploads.map { $0.remapped(to: .hard) }
            p.save()
            return p
        }
        return Progress()
    }

    /// 移除中間難度：舊的「普通」過關併入簡單（只用來解鎖，不帶時間），待上傳成績丟掉。
    /// 有變動就回傳 true。
    private mutating func migrateRemovedNormalMode() -> Bool {
        // 簡單模式不計時，所以待上傳裡的簡單成績一定是舊「普通」解碼過來的
        let hadPendingEasy = pendingUploads.contains { $0.mode == .easy }
        guard !normal.isEmpty || hadPendingEasy else { return false }
        for (id, rec) in normal where easy[id] == nil {
            easy[id] = ClearRecord(mode: .easy, gridSize: rec.gridSize, pieceCount: rec.pieceCount,
                                   clears: rec.clears, lastCleared: rec.lastCleared)
        }
        normal = [:]
        pendingUploads.removeAll { $0.mode == .easy }
        return true
    }

    private struct LegacyV2: Decodable {
        var easy: [String: ClearRecord]
        var normal: [String: ClearRecord]
        var pendingUploads: [ClearTime]
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }
}

/// 把 n×n 方格隨機切成 k 塊彼此相連的板塊，每塊 minCells ~ (n²-2n) 格，且任兩塊形狀不同（旋轉後也不重合）。
/// 成長時還沒長到 minCells 的板塊優先長，所以幾乎每次都能達到最少格數，不用大量重試
/// （模擬：10×10 · 13 塊（現在已拿掉）、最少 6 格，中位數約 13 次嘗試、最差約 70 次）。
/// 有大板塊規則時，指定 1～2 塊在長到最少格數之後優先長到目標格數（長到就停），再檢查規則
/// （模擬：加上大板塊規則後，現有 18 關裡最難的 6×6 · 8 塊中位數約 12 次、最差約 100 次）。
enum PuzzleGenerator {
    /// 一塊板塊的正解：cells 為正解方向（已正規化），origin 為外框左上角在盤面上的格子。
    struct Solution {
        let cells: [Cell]
        let origin: Cell
    }

    /// 大板塊規則換算成格數：至少一塊落在 single，或最大兩塊合計落在 pair（兩個都有時任一個符合就行）
    struct BigPieceBands: Equatable {
        let single: ClosedRange<Int>?
        let pair: ClosedRange<Int>?

        init?(rule: GameConfig.BigPieceRule, gridSize n: Int) {
            // 1.4 × 5 在浮點數是 7.000000000000001：先扣一點點再無條件進位，避免變成 8
            func band(_ low: Double, _ high: Double) -> ClosedRange<Int>? {
                let lower = max(1, Int((low * Double(n) - 1e-9).rounded(.up)))
                let upper = Int((high * Double(n) + 1e-9).rounded(.down))
                return lower <= upper ? lower...upper : nil
            }
            single = band(rule.singleMin, rule.singleMax)
            pair = band(rule.pairMin, rule.pairMax)
            if single == nil && pair == nil { return nil }
        }

        func isSatisfied(by sizes: [Int]) -> Bool {
            if let single, sizes.contains(where: { single.contains($0) }) { return true }
            let top = sizes.sorted(by: >)
            if let pair, top.count >= 2, pair.contains(top[0] + top[1]) { return true }
            return false
        }
    }

    static func generate(gridSize n: Int, pieces k: Int, minCells: Int = 1,
                         bigPieces: BigPieceBands? = nil) -> [Solution] {
        let total = n * n
        let k = min(max(k, 1), total)
        let cap = max(1, n * n - 2 * n)
        // 最少格數 × 塊數不能超過盤面，也不能超過單塊上限
        let minCells = min(max(minCells, 1), total / k, cap)
        // 大板塊規則：先試一段時間（最多 5000 次或 0.3 秒）；生不出來就不套用，照一般方式出題
        if let bigPieces, k >= 2 {
            let bigDeadline = Date().addingTimeInterval(0.3)
            var bigTries = 0
            while bigTries < 5000 && Date() < bigDeadline {
                bigTries += 1
                if let result = attempt(n: n, k: k, cap: cap, minCells: minCells, bigPieces: bigPieces),
                   allDistinct(result.map(\.cells)) { return result }
            }
        }
        // 形狀不重複：目前各關卡通常幾十次內就成功；保險起見以時間為上限（最多約 1.5 秒）重試。
        var fallback: [Solution]?
        let deadline = Date().addingTimeInterval(1.5)
        var tries = 0
        while tries < 2000 || Date() < deadline {
            tries += 1
            guard let result = attempt(n: n, k: k, cap: cap, minCells: minCells) else { continue }
            if allDistinct(result.map(\.cells)) { return result }
            if fallback == nil { fallback = result }
        }
        if let fallback { return fallback } // 極罕見：退而求其次，允許重複形狀
        // 理論上不會走到這裡；保底：不設上限、不限最少格數（必定成功）
        return attempt(n: n, k: k, cap: total, minCells: 1)
            ?? [Solution(cells: (0..<total).map { Cell(c: $0 % n, r: $0 / n) }, origin: Cell(c: 0, r: 0))]
    }

    private static func attempt(n: Int, k: Int, cap: Int, minCells: Int,
                                bigPieces: BigPieceBands? = nil) -> [Solution]? {
        let total = n * n
        var owner = Array(repeating: -1, count: total)
        var regions: [[Int]] = []
        // 每塊一個隨機「成長速度」，讓板塊大小有大有小
        let weights = (0..<k).map { _ in Double.random(in: 0.25...1.75) }
        // 大板塊：第 0 塊（或第 0、1 塊）的目標格數；長到目標就停。起點是隨機撒的，所以第幾塊不影響位置
        var target = Array(repeating: minCells, count: k)
        var limit = Array(repeating: cap, count: k)
        if let bigPieces {
            let usePair: Bool
            switch (bigPieces.single, bigPieces.pair) {
            case (.some, .some): usePair = Bool.random()
            case (nil, .some): usePair = true
            default: usePair = false
            }
            if usePair, let pair = bigPieces.pair, k >= 2 {
                let sum = Int.random(in: pair)
                let lower = (sum + 1) / 2   // 第 0 塊是比較大的那塊
                var upper = sum - minCells
                if let single = bigPieces.single { upper = min(upper, single.upperBound) }
                upper = max(upper, lower)
                let first = min(Int.random(in: lower...upper), cap)
                let second = min(max(sum - first, 1), cap)
                target[0] = first; limit[0] = first
                target[1] = second; limit[1] = second
            } else if let single = bigPieces.single {
                let size = min(Int.random(in: single), cap)
                target[0] = size; limit[0] = size
            }
        }

        for (i, idx) in Array(0..<total).shuffled().prefix(k).enumerated() {
            owner[idx] = i
            regions.append([idx])
        }

        var remaining = total - k
        while remaining > 0 {
            var growable: [(region: Int, frontier: [Int])] = []
            for (i, cells) in regions.enumerated() where cells.count < limit[i] {
                var frontier = Set<Int>()
                for idx in cells {
                    for nb in neighbors(of: idx, n: n) where owner[nb] == -1 { frontier.insert(nb) }
                }
                if !frontier.isEmpty { growable.append((i, Array(frontier))) }
            }
            guard !growable.isEmpty else { return nil } // 被卡住，重來
            // 還沒長到最少格數的板塊優先長（都長到了才照各自的成長速度）
            let small = growable.filter { regions[$0.region].count < minCells }
            if !small.isEmpty {
                growable = small
            } else {
                // 接著讓大板塊長到目標格數
                let big = growable.filter { regions[$0.region].count < target[$0.region] }
                if !big.isEmpty { growable = big }
            }

            let sum = growable.reduce(0) { $0 + weights[$1.region] }
            var roll = Double.random(in: 0..<sum)
            var pick = growable[growable.count - 1]
            for g in growable {
                roll -= weights[g.region]
                if roll < 0 { pick = g; break }
            }
            let cell = pick.frontier.randomElement()!
            owner[cell] = pick.region
            regions[pick.region].append(cell)
            remaining -= 1
        }
        // 被別的板塊包住、沒長到最少格數：重來
        guard regions.allSatisfy({ $0.count >= minCells }) else { return nil }
        // 大板塊規則看實際格數（別的板塊可能長得比指定的還大）
        if let bigPieces, !bigPieces.isSatisfied(by: regions.map(\.count)) { return nil }
        // 打亂順序：指定的大板塊不會總是排在托盤第一個
        return regions.shuffled().map { region in
            let cells = region.map { Cell(c: $0 % n, r: $0 / n) }
            let origin = Cell(c: cells.map(\.c).min() ?? 0, r: cells.map(\.r).min() ?? 0)
            return Solution(cells: PieceShape.normalized(cells), origin: origin)
        }
    }

    private static func allDistinct(_ pieces: [[Cell]]) -> Bool {
        var seen = Set<[Cell]>()
        for piece in pieces where !seen.insert(PieceShape.canonical(piece)).inserted { return false }
        return true
    }

    private static func neighbors(of idx: Int, n: Int) -> [Int] {
        let c = idx % n, r = idx / n
        var result: [Int] = []
        if c > 0 { result.append(idx - 1) }
        if c < n - 1 { result.append(idx + 1) }
        if r > 0 { result.append(idx - n) }
        if r < n - 1 { result.append(idx + n) }
        return result
    }
}

// MARK: - 關卡進行中的存檔

/// 某模式某一關進行到一半的盤面。
struct SavedBoard: Codable {
    var pieces: [SavedPiece]
    var elapsed: TimeInterval
    /// 題目 id（困難過關後上傳題庫用；題庫題目就是題庫的 id）
    var puzzleID: String?
    /// 這局用了幾次提示
    var hintCount: Int = 0
    /// 玩家是否已按「要，開始拼圖」（false：還在決定要不要玩這一關）
    var started: Bool = true
    /// 第一次提示是在玩超過懲罰時間後才用的：不加時間
    var hintPenaltyWaived: Bool = false
    /// 這局提示實際加的秒數（= 懲罰時間 − 提示當下已玩的時間，最少 0）；舊存檔沒有這個欄位
    var hintPenaltySeconds: Double? = nil
    /// 已經主動問過要不要提示（玩超過懲罰時間時只問一次）
    var hintOffered: Bool = false
    /// 已超過「放棄時間 + 提示懲罰」：這局成績固定為上限
    var scoreCapped: Bool = false
}

extension SavedBoard {
    // 舊存檔沒有 puzzleID / hintCount / started 等欄位（舊存檔都當作已經開始）
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pieces = try c.decode([SavedPiece].self, forKey: .pieces)
        elapsed = try c.decode(TimeInterval.self, forKey: .elapsed)
        puzzleID = try c.decodeIfPresent(String.self, forKey: .puzzleID)
        hintCount = try c.decodeIfPresent(Int.self, forKey: .hintCount)
            ?? (pieces.contains { $0.hinted } ? 1 : 0)
        started = try c.decodeIfPresent(Bool.self, forKey: .started) ?? true
        hintPenaltyWaived = try c.decodeIfPresent(Bool.self, forKey: .hintPenaltyWaived) ?? false
        hintPenaltySeconds = try c.decodeIfPresent(Double.self, forKey: .hintPenaltySeconds)
        hintOffered = try c.decodeIfPresent(Bool.self, forKey: .hintOffered) ?? false
        scoreCapped = try c.decodeIfPresent(Bool.self, forKey: .scoreCapped) ?? false
    }
}

/// 每個模式、每一關各存一份盤面，直到過關（或重整）才清除。
struct BoardStore: Codable {
    private static let saveKey = "CubePuzzle.boards.v2"
    private static let legacyKeyV1 = "CubePuzzle.boards.v1"

    private var boards: [String: SavedBoard] = [:]

    private static func key(_ mode: GameMode, _ level: LevelSpec) -> String {
        "\(mode.rawValue)/\(level.id)"
    }

    func board(mode: GameMode, level: LevelSpec) -> SavedBoard? {
        boards[Self.key(mode, level)]
    }

    mutating func set(_ board: SavedBoard, mode: GameMode, level: LevelSpec) {
        boards[Self.key(mode, level)] = board
    }

    mutating func remove(mode: GameMode, level: LevelSpec) {
        boards[Self.key(mode, level)] = nil
    }

    // 正規遊戲（campaign/…）與重玩紀錄（replay/…）的盤面，用自訂 key 存
    func board(forKey key: String) -> SavedBoard? { boards[key] }

    mutating func set(_ board: SavedBoard, forKey key: String) { boards[key] = board }

    mutating func remove(forKey key: String) { boards[key] = nil }

    /// 移除某個開頭的所有盤面（例如重新開始正規遊戲）；舊版題庫的盤面（bank/…）也用這個清掉
    mutating func removeAll(prefix: String) {
        for key in boards.keys where key.hasPrefix(prefix) { boards[key] = nil }
    }

    static func load() -> BoardStore {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: saveKey),
           let store = try? JSONDecoder().decode(BoardStore.self, from: data) {
            return store
        }
        // 舊版 v1：當時的「普通」盤面就是現在的「困難」
        if let data = defaults.data(forKey: legacyKeyV1),
           let old = try? JSONDecoder().decode(BoardStore.self, from: data) {
            var store = BoardStore()
            for (key, board) in old.boards {
                let newKey = key.hasPrefix("normal/") ? "hard/" + key.dropFirst("normal/".count) : key
                store.boards[newKey] = board
            }
            store.save()
            return store
        }
        return BoardStore()
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }
}
