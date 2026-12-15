import Foundation

// MARK: - 正規遊戲（從第 1 關開始一路玩到最後一關）

/// 一次正規遊戲的進度：玩到第幾關、已完成關卡的成績總和。
/// 存在手機裡，下次進來可以「繼續遊戲」或「重新開始」。
struct CampaignRun: Codable, Equatable {
    let id: UUID
    let mode: GameMode
    /// 目前要玩的關卡（LevelCatalog.levels 的 index）
    var levelIndex: Int
    /// 已完成關卡的成績總和（毫秒；放棄、超時以上限計）
    var totalMs: Int
    /// 已完成幾關
    var completedLevels: Int
    let startedAt: Date
    /// 開始時的關卡清單（關卡改了就不能接著玩，總時間也不能比）
    let levelIDs: [String]
    /// 開始時的排行榜版本（關卡或計分規則改了，玩到一半的進度作廢，不會把兩套規則的成績加在一起）
    let rankingVersion: String?
    /// 這次遊戲剩下的提示次數（普通模式用；舊存檔沒有 = 一開始的次數）
    private var hintsRemaining: Int?

    /// 這次遊戲總共用了幾次提示（免費 + 看廣告；排行榜全破時先比這個）
    private var hintsUsedCount: Int?

    var hintsLeft: Int {
        get { hintsRemaining ?? CampaignRules.startingHints }
        set { hintsRemaining = max(0, newValue) }
    }

    var hintsUsed: Int {
        get { hintsUsedCount ?? 0 }
        set { hintsUsedCount = max(0, newValue) }
    }

    init(mode: GameMode) {
        id = UUID()
        self.mode = mode
        levelIndex = 0
        totalMs = 0
        completedLevels = 0
        startedAt = Date()
        levelIDs = LevelCatalog.levels.map(\.id)
        rankingVersion = RankingVersion.current
        hintsRemaining = CampaignRules.startingHints
        hintsUsedCount = 0
    }

    /// 關卡清單、計分規則都沒變，進度在範圍內才能接著玩
    var isValid: Bool {
        levelIDs == LevelCatalog.levels.map(\.id)
            && rankingVersion == RankingVersion.current
            && LevelCatalog.levels.indices.contains(levelIndex)
    }

    /// 這次正規遊戲的盤面存檔都用這個開頭（重新開始時一次清掉）
    static func boardPrefix(mode: GameMode) -> String { "campaign/\(mode.rawValue)/" }

    /// 某一關的盤面存檔 key
    func boardKey(for level: LevelSpec) -> String {
        Self.boardPrefix(mode: mode) + "\(id.uuidString)/\(level.id)"
    }
}

/// 每個難度各存一份正規遊戲進度
enum CampaignStore {
    private static let saveKey = "SquarePuzzle.campaign.v1"

    private static var all: [String: CampaignRun] {
        get {
            guard let data = UserDefaults.standard.data(forKey: saveKey),
                  let runs = try? JSONDecoder().decode([String: CampaignRun].self, from: data) else { return [:] }
            return runs
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: saveKey)
            }
        }
    }

    /// 進行中的正規遊戲（關卡清單改過的舊進度視為無效）
    static func run(for mode: GameMode) -> CampaignRun? {
        guard let run = all[mode.rawValue], run.isValid else { return nil }
        return run
    }

    static func save(_ run: CampaignRun) {
        var runs = all
        runs[run.mode.rawValue] = run
        all = runs
    }

    static func clear(mode: GameMode) {
        var runs = all
        runs[mode.rawValue] = nil
        all = runs
    }
}

// MARK: - 自己玩過的題目（最近 10 局，只存在手機裡）

/// 題目裡的一塊板塊：正解形狀、正解位置、開局旋轉（順時針 90° 的次數）
struct PuzzlePiece: Codable, Equatable {
    var cells: [Cell]
    var origin: Cell
    var turns: Int
}

/// 玩過的一局：題目內容 + 成績。可以從「我的紀錄」再玩一次（不會更新線上成績）。
struct HistoryEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let playedAt: Date
    let mode: GameMode
    let gridSize: Int
    let pieces: [PuzzlePiece]
    /// 這局的成績（毫秒；放棄、超時以上限計）
    let scoreMs: Int
    let hints: Int
    let outcome: RoundOutcome
    /// 是不是正規遊戲裡玩的
    let fromCampaign: Bool

    var pieceCount: Int { pieces.count }
    var level: LevelSpec { LevelSpec(gridSize: gridSize, pieceCount: pieceCount) }

    /// 重玩時的盤面存檔 key
    var boardKey: String { "replay/\(id.uuidString)" }

    /// 轉成開局盤面（依當時的開局角度擺放，板塊都在上方待放區）
    func makeSavedPieces() -> [SavedPiece] {
        let hueOffset = Double.random(in: 0..<1)
        let hues = (0..<pieces.count).map {
            (hueOffset + Double($0) / Double(pieces.count)).truncatingRemainder(dividingBy: 1)
        }.shuffled()
        return pieces.enumerated().map { i, piece in
            let solution = PieceShape.normalized(piece.cells)
            return SavedPiece(
                solutionCells: solution,
                solutionOrigin: piece.origin,
                cells: PieceShape.rotated(solution, times: mode.allowsRotation ? piece.turns : 0),
                gridOrigin: nil,
                hinted: false,
                hue: hues[i],
                brightness: i % 2 == 0 ? 0.95 : 0.8,
                initialTurns: piece.turns
            )
        }
    }
}

/// 最近 10 局（新的在前面），存在手機裡
enum PlayHistory {
    static let limit = 10
    private static let saveKey = "SquarePuzzle.history.v1"

    static var entries: [HistoryEntry] {
        guard let data = UserDefaults.standard.data(forKey: saveKey),
              let list = try? JSONDecoder().decode([HistoryEntry].self, from: data) else { return [] }
        return list
    }

    static func add(_ entry: HistoryEntry) {
        var list = entries
        list.insert(entry, at: 0)
        if list.count > limit { list.removeLast(list.count - limit) }
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: saveKey)
        }
    }
}

// MARK: - 舊版資料清理

/// 題庫、舊排行統計、舊遠端設定已經不用了：第一次啟動新版時清掉手機裡的舊資料（只做一次）
enum LegacyCleanup {
    private static let doneKey = "SquarePuzzle.legacyCleanup.v1"

    /// 這次有清理就回傳 true（呼叫的人可以順便清掉舊的題庫盤面）
    @discardableResult
    static func runOnce() -> Bool {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return false }
        for key in ["SquarePuzzle.bank.v1", "SquarePuzzle.rankingStats.v1", "SquarePuzzle.config.v1"] {
            defaults.removeObject(forKey: key)
        }
        if let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? FileManager.default.removeItem(at: base.appendingPathComponent("SquarePuzzle/bank_cache.json"))
        }
        defaults.set(true, forKey: doneKey)
        return true
    }
}

// MARK: - 提示時的免廣告推銷

/// 每按 3~5 次提示（還沒購買免廣告時），改跳一次「看廣告拿提示／購買免廣告」的選擇
enum HintUpsell {
    private static let countKey = "SquarePuzzle.hintUpsell.count"
    private static let nextKey = "SquarePuzzle.hintUpsell.next"

    /// 記一次按提示；這次要跳推銷視窗就回傳 true（並重新抽下一次的間隔）
    static func registerPress() -> Bool {
        let defaults = UserDefaults.standard
        var next = defaults.integer(forKey: nextKey)
        if next <= 0 { next = Int.random(in: 3...5) }
        let count = defaults.integer(forKey: countKey) + 1
        if count >= next {
            defaults.set(0, forKey: countKey)
            defaults.set(Int.random(in: 3...5), forKey: nextKey)
            return true
        }
        defaults.set(count, forKey: countKey)
        defaults.set(next, forKey: nextKey)
        return false
    }
}
