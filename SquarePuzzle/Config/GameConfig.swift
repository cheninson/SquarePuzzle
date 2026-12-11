import Foundation

/// 可由遠端（Firebase Remote Config）調整的遊戲內容。
/// 預設值 = 目前遊戲的設定；遠端抓到的新設定會存起來，「下次啟動」才生效，
/// 避免玩到一半關卡清單改變。
struct GameConfig: Codable, Equatable {
    struct Stage: Codable, Equatable {
        var gridSize: Int
        var minPieces: Int
        var maxPieces: Int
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

    static let defaultHintRules: [HintRule] = [
        HintRule(gridSize: 5, penaltyMinutes: 2, minPieces: 2),
        HintRule(gridSize: 6, penaltyMinutes: 3, minPieces: 2),
        HintRule(gridSize: 7, penaltyMinutes: 4, minPieces: 3),
        HintRule(gridSize: 8, penaltyMinutes: 5, minPieces: 3),
        HintRule(gridSize: 9, penaltyMinutes: 6, minPieces: 4),
        HintRule(gridSize: 10, penaltyMinutes: 7, minPieces: 4),
    ]

    static let `default` = GameConfig(
        stages: [
            Stage(gridSize: 5, minPieces: 4, maxPieces: 7),
            Stage(gridSize: 6, minPieces: 6, maxPieces: 9),
            Stage(gridSize: 7, minPieces: 7, maxPieces: 10),
            Stage(gridSize: 8, minPieces: 8, maxPieces: 11),
            Stage(gridSize: 9, minPieces: 9, maxPieces: 12),
            Stage(gridSize: 10, minPieces: 10, maxPieces: 13),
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
        freeHintsPerLevel: 1         // 第 1 次提示不用看廣告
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
            return Stage(gridSize: n, minPieces: low, maxPieces: high)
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
    }
}

/// 目前生效的設定：啟動時從快取讀一次，整個執行期間固定不變。
enum GameConfigStore {
    /// v2：關卡改成 9×9 9~12 塊、10×10 10~13 塊，並換成新的提示規則。
    /// 換 key 讓舊版存下來的遠端設定（9×9 到 13 塊、10×10 到 15 塊）不再生效。
    private static let cacheKey = "SquarePuzzle.config.v2"

    static let current: GameConfig = {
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
