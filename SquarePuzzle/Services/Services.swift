import Foundation

// MARK: - 服務介面（遊戲只依賴這些介面，Firebase／廣告 SDK 都在實作裡）

/// 遠端遊戲設定來源（例如 Firebase Remote Config）
protocol GameConfigProvider {
    func fetchConfig() async -> GameConfig?
}

/// 排行榜（例如 Firestore）：每個玩家只留正規遊戲（普通模式）最好的一次
/// （過的關越多越前面；關數一樣時間越短越前面）
protocol RankingService {
    /// 上傳最好的一次；成功（或伺服器上已經有更好的成績）回傳 true
    /// （version：排行榜版本，關卡或計分規則不同就是不同的排行榜）
    func uploadRun(_ result: RunResult, version: String, nickname: String, playerID: String) async -> Bool
    /// 前 limit 名。失敗回傳 nil
    func fetchTopRuns(limit: Int) async -> [TimeRankEntry]?
    /// 比 result 更好的人數 + 1 = 名次；失敗回傳 nil
    func fetchRunRank(_ result: RunResult) async -> Int?
}

/// 分數排行榜（Match3、寶石旋轉）：每個玩家每個排行榜只留最高分
protocol ScoreRankingService {
    /// 上傳最高分；成功（或伺服器上已經有更高的分數）回傳 true
    func uploadScore(board: ScoreBoard, score: Int, nickname: String, playerID: String) async -> Bool
    /// 前 limit 名（分數由高到低）；失敗回傳 nil
    func fetchTopScores(_ board: ScoreBoard, limit: Int) async -> [ScoreRankEntry]?
    /// 比 score 更高的人數 + 1 = 名次；失敗回傳 nil
    func fetchScoreRank(_ board: ScoreBoard, score: Int) async -> Int?
}

/// 只有 SDK 確認取得獎勵時回傳 earned，並在廣告關閉後呼叫一次 completion。
protocol RewardedAdService {
    func showRewardedAd(completion: @escaping (RewardedAdResult) -> Void)
}

// MARK: - 服務註冊

enum Services {
    static var configProvider: GameConfigProvider?
    static var ranking: RankingService?
    static var scoreRanking: ScoreRankingService?
    static var ads: RewardedAdService = AdMobService.shared

    /// App 啟動時呼叫一次：有 Firebase 就啟用 Firebase 實作
    static func bootstrap() {
        PlayerProfile.removeLegacyNickname()
        FirebaseBootstrap.configureIfAvailable()
        configProvider = FirebaseBootstrap.makeConfigProvider()
        ranking = FirebaseBootstrap.makeRanking()
        scoreRanking = FirebaseBootstrap.makeScoreRanking()
    }

    /// 啟動後在背景做：匿名登入、抓遠端設定（下次啟動生效）
    static func refreshRemoteContent() async {
        _ = await PlayerIdentity.currentID()
        await TimeRankingStore.shared.sync()   // 上次沒傳成功的排行成績
        await ScoreRankingStore.shared.sync()  // Match3、寶石旋轉
        await GameConfigStore.refresh(using: configProvider)
    }
}

/// 玩家身分（排行榜用）。
/// - 有 Firebase Auth：用匿名登入的 uid（安全規則會檢查上傳的 playerID 必須是自己的 uid）
/// - 沒有 Firebase：用本機產生的 UUID
enum PlayerIdentity {
    private static let key = "SquarePuzzle.playerID"

    /// 取得目前玩家 id；Firebase Auth 已啟用但登入失敗時回傳 nil（這時不要上傳，等下次再試）
    static func currentID() async -> String? {
        if FirebaseBootstrap.usesAuth {
            return await FirebaseBootstrap.signedInUserID()
        }
        return localID
    }

    private static var localID: String {
        if let existing = UserDefaults.standard.string(forKey: key) { return existing }
        let new = UUID().uuidString
        UserDefaults.standard.set(new, forKey: key)
        return new
    }
}
