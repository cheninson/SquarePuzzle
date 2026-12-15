import Foundation

/// 可由遠端（Firebase Remote Config）調整的遊戲內容。
/// 預設值 = 目前遊戲的設定；遠端抓到的新設定會存起來，「下次啟動」才生效，
/// 避免玩到一半關卡清單改變。
struct GameConfig: Codable, Equatable {
    struct Stage: Codable, Equatable {
        var gridSize: Int
        var minPieces: Int
        var maxPieces: Int
        /// 每塊板塊最少幾格（預設 = 邊長 − 4：5×5 1 格、6×6 2 格 … 10×10 6 格）
        var minCells: Int

        static func defaultMinCells(gridSize n: Int) -> Int { max(1, n - 4) }

        init(gridSize: Int, minPieces: Int, maxPieces: Int, minCells: Int? = nil) {
            self.gridSize = gridSize
            self.minPieces = minPieces
            self.maxPieces = maxPieces
            self.minCells = minCells ?? Self.defaultMinCells(gridSize: gridSize)
        }

        // 舊的快取、遠端設定沒有 minCells：用預設值
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let n = try c.decode(Int.self, forKey: .gridSize)
            let low = try c.decode(Int.self, forKey: .minPieces)
            let high = try c.decode(Int.self, forKey: .maxPieces)
            let cells = try c.decodeIfPresent(Int.self, forKey: .minCells)
            self.init(gridSize: n, minPieces: low, maxPieces: high, minCells: cells)
        }
    }

    /// 大板塊規則：每關至少一塊的格數落在「邊長 × singleMin ~ singleMax」，
    /// 或最大的兩塊加起來落在「邊長 × pairMin ~ pairMax」。
    /// excludedLevels 裡的關卡（id，例如 "6x6-9"）不套用；生成時試一段時間生不出來也會不套用。
    struct BigPieceRule: Codable, Equatable {
        var singleMin: Double
        var singleMax: Double
        var pairMin: Double
        var pairMax: Double
        var excludedLevels: [String]
    }

    /// 各方格大小的提示規則
    struct HintRule: Codable, Equatable {
        var gridSize: Int
        /// 提示的時間懲罰（分鐘）
        var penaltyMinutes: Double
        /// 一次提示至少標出幾塊板塊（格子數仍要落在 hintCellsMin ~ hintCellsMax）
        var minPieces: Int
    }

    /// 遊戲階段（方格大小與板塊數範圍），依序遊玩
    var stages: [Stage]
    /// 簡單模式開局預排的格子比例（目前兩種模式都從空盤開始，保留給遠端設定相容）
    var easyPresetFraction: Double
    var normalPresetMin: Double
    var normalPresetMax: Double
    /// 預排的容許範圍（以盤面格子數計）
    var toleranceMin: Double
    var toleranceMax: Double
    /// 一次提示標出的格子比例範圍（以盤面格子數計），預設 1/3 ~ 1/2
    var hintCellsMin: Double
    var hintCellsMax: Double
    /// 各方格大小的提示懲罰與最少板塊數
    var hintRules: [HintRule]
    /// 放棄／超時的基本時間（分鐘）：成績 = 這個時間 + 提示懲罰
    var giveUpMinutes: Double
    /// 提示、重整是否要看廣告
    var adRequiredForHint: Bool
    var adRequiredForRefresh: Bool
    /// 電腦難度星等門檻（單位 = 方格邊長 × 板塊數秒）
    var starThresholds: [Double]
    /// 板塊數達到這個數量以上的關卡，第一次提示不用看廣告
    var freeHintMinPieces: Int
    /// 這類關卡每關前幾次提示不用看廣告
    var freeHintsPerLevel: Int
    /// 大板塊規則（nil = 不套用）
    var bigPieceRule: BigPieceRule?

    static let defaultHintRules: [HintRule] = [
        HintRule(gridSize: 5, penaltyMinutes: 2, minPieces: 2),
        HintRule(gridSize: 6, penaltyMinutes: 3, minPieces: 2),
        HintRule(gridSize: 7, penaltyMinutes: 4, minPieces: 3),
        HintRule(gridSize: 8, penaltyMinutes: 5, minPieces: 3),
        HintRule(gridSize: 9, penaltyMinutes: 6, minPieces: 4),
        HintRule(gridSize: 10, penaltyMinutes: 7, minPieces: 4),
    ]

    static let `default` = GameConfig(
        // 2026-12-15：每個方格拿掉最後一關（24 關 → 18 關）
        stages: [
            Stage(gridSize: 5, minPieces: 4, maxPieces: 6),
            Stage(gridSize: 6, minPieces: 6, maxPieces: 8),
            Stage(gridSize: 7, minPieces: 7, maxPieces: 9),
            Stage(gridSize: 8, minPieces: 8, maxPieces: 10),
            Stage(gridSize: 9, minPieces: 9, maxPieces: 11),
            Stage(gridSize: 10, minPieces: 10, maxPieces: 12),
        ],
        easyPresetFraction: 1.0 / 3,
        normalPresetMin: 1.0 / 3,
        normalPresetMax: 1.0 / 2,
        toleranceMin: 0.25,
        toleranceMax: 0.5,
        hintCellsMin: 1.0 / 3,
        hintCellsMax: 1.0 / 2,
        hintRules: defaultHintRules,
        giveUpMinutes: 10,
        adRequiredForHint: true,
        adRequiredForRefresh: true,
        // 間距：1→2 星 0.5、2→3 星 1、3→4 星 2、4→5 星 3 個單位
        starThresholds: [1, 1.5, 2.5, 4.5],
        freeHintMinPieces: 10,       // 10 塊以上的關卡
        freeHintsPerLevel: 1,        // 第 1 次提示不用看廣告
        // 一塊 1.4~1.6 倍邊長，或最大兩塊合計 2~2.4 倍邊長。
        // 18 關全部套用（原本排除的 6×6 · 9 塊已經拿掉；要排除某關就把 id 寫進 excludedLevels）
        bigPieceRule: BigPieceRule(singleMin: 1.4, singleMax: 1.6, pairMin: 2.0, pairMax: 2.4,
                                   excludedLevels: [])
    )

    /// 某個方格大小的提示規則；表裡沒有的大小用公式推算（懲罰 = 邊長 − 3 分鐘）
    func hintRule(gridSize n: Int) -> HintRule {
        if let rule = hintRules.first(where: { $0.gridSize == n }) { return rule }
        return HintRule(gridSize: n, penaltyMinutes: Double(max(1, n - 3)), minPieces: max(2, 2 + (n - 5) / 2))
    }

    /// 遠端資料可能有錯：修正到安全範圍，修不了的回到預設值
    func validated() -> GameConfig {
        var c = self
        c.stages = stages.compactMap { s in
            let n = min(max(s.gridSize, 3), 12)
            let low = min(max(s.minPieces, 1), n * n)
            let high = min(max(s.maxPieces, low), n * n)
            // 最少格數 × 最多塊數不能超過盤面
            let cells = min(max(s.minCells, 1), max(1, (n * n) / high))
            return Stage(gridSize: n, minPieces: low, maxPieces: high, minCells: cells)
        }
        if c.stages.isEmpty { c.stages = GameConfig.default.stages }

        func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }
        c.toleranceMin = clamp(toleranceMin)
        c.toleranceMax = max(clamp(toleranceMax), c.toleranceMin)
        c.easyPresetFraction = clamp(easyPresetFraction)
        c.normalPresetMin = clamp(normalPresetMin)
        c.normalPresetMax = max(clamp(normalPresetMax), c.normalPresetMin)
        c.hintCellsMin = clamp(hintCellsMin)
        c.hintCellsMax = max(clamp(hintCellsMax), c.hintCellsMin)
        c.hintRules = hintRules.map {
            HintRule(gridSize: $0.gridSize, penaltyMinutes: max(0, $0.penaltyMinutes), minPieces: max(1, $0.minPieces))
        }
        if c.hintRules.isEmpty { c.hintRules = GameConfig.defaultHintRules }
        c.giveUpMinutes = max(1, giveUpMinutes)
        // 星等門檻要剛好 4 個、大於 0、由小到大
        let thresholdsValid = starThresholds.count == 4
            && starThresholds.allSatisfy { $0 > 0 }
            && zip(starThresholds, starThresholds.dropFirst()).allSatisfy { $0 < $1 }
        if !thresholdsValid { c.starThresholds = GameConfig.default.starThresholds }
        c.freeHintMinPieces = max(1, freeHintMinPieces)
        c.freeHintsPerLevel = max(0, freeHintsPerLevel)
        if var rule = bigPieceRule {
            rule.singleMin = max(0, rule.singleMin)
            rule.singleMax = max(rule.singleMax, rule.singleMin)
            rule.pairMin = max(0, rule.pairMin)
            rule.pairMax = max(rule.pairMax, rule.pairMin)
            c.bigPieceRule = rule
        }
        return c
    }
}

extension GameConfig {
    // 遠端 JSON 少欄位時用預設值補上，方便只改其中幾項（舊版已移除的欄位會被忽略）
    init(from decoder: Decoder) throws {
        let d = GameConfig.default
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stages = try c.decodeIfPresent([Stage].self, forKey: .stages) ?? d.stages
        easyPresetFraction = try c.decodeIfPresent(Double.self, forKey: .easyPresetFraction) ?? d.easyPresetFraction
        normalPresetMin = try c.decodeIfPresent(Double.self, forKey: .normalPresetMin) ?? d.normalPresetMin
        normalPresetMax = try c.decodeIfPresent(Double.self, forKey: .normalPresetMax) ?? d.normalPresetMax
        toleranceMin = try c.decodeIfPresent(Double.self, forKey: .toleranceMin) ?? d.toleranceMin
        toleranceMax = try c.decodeIfPresent(Double.self, forKey: .toleranceMax) ?? d.toleranceMax
        hintCellsMin = try c.decodeIfPresent(Double.self, forKey: .hintCellsMin) ?? d.hintCellsMin
        hintCellsMax = try c.decodeIfPresent(Double.self, forKey: .hintCellsMax) ?? d.hintCellsMax
        hintRules = try c.decodeIfPresent([HintRule].self, forKey: .hintRules) ?? d.hintRules
        giveUpMinutes = try c.decodeIfPresent(Double.self, forKey: .giveUpMinutes) ?? d.giveUpMinutes
        adRequiredForHint = try c.decodeIfPresent(Bool.self, forKey: .adRequiredForHint) ?? d.adRequiredForHint
        adRequiredForRefresh = try c.decodeIfPresent(Bool.self, forKey: .adRequiredForRefresh) ?? d.adRequiredForRefresh
        starThresholds = try c.decodeIfPresent([Double].self, forKey: .starThresholds) ?? d.starThresholds
        freeHintMinPieces = try c.decodeIfPresent(Int.self, forKey: .freeHintMinPieces) ?? d.freeHintMinPieces
        freeHintsPerLevel = try c.decodeIfPresent(Int.self, forKey: .freeHintsPerLevel) ?? d.freeHintsPerLevel
        // 遠端寫 "bigPieceRule": null 就是關掉；沒寫這個欄位才用預設值
        if c.contains(.bigPieceRule) {
            bigPieceRule = try c.decodeIfPresent(BigPieceRule.self, forKey: .bigPieceRule)
        } else {
            bigPieceRule = d.bigPieceRule
        }
    }
}

/// 目前生效的設定：啟動時從快取讀一次，整個執行期間固定不變。
enum GameConfigStore {
    /// v2：關卡改成 9×9 9~12 塊、10×10 10~13 塊，並換成新的提示規則。
    /// v3（2026-12-15）：關卡改成 18 關，遠端參數也換成 game_config_v3；
    /// 換 key 讓舊版存下來的遠端設定（24 關）不再生效。
    private static let cacheKey = "SquarePuzzle.config.v3"
    private static let legacyCacheKeys = ["SquarePuzzle.config.v1", "SquarePuzzle.config.v2"]

    static let current: GameConfig = {
        legacyCacheKeys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let config = try? JSONDecoder().decode(GameConfig.self, from: data) else { return .default }
        return config.validated()
    }()

    /// 從遠端抓設定，存起來下次啟動生效
    static func refresh(using provider: GameConfigProvider?) async {
        guard let provider, let fetched = await provider.fetchConfig() else { return }
        if let data = try? JSONEncoder().encode(fetched.validated()) {
            UserDefaults.standard.set(data, forKey: cacheKey)
        }
    }
}
