import Foundation

// Firebase 實作。用 #if canImport 包起來：
// 還沒用 Swift Package Manager 加入 Firebase 時，這些程式不會編譯，App 照樣能跑（使用本機預設值）。
// 加入 FirebaseCore / FirebaseRemoteConfig / FirebaseFirestore 並放入 GoogleService-Info.plist 後自動啟用。

#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseRemoteConfig)
import FirebaseRemoteConfig
#endif
#if canImport(FirebaseFirestore)
import FirebaseFirestore
#endif
#if canImport(FirebaseAuth)
import FirebaseAuth
#endif
#if canImport(FirebaseAppCheck)
import FirebaseAppCheck
#endif

/// 只在開發版輸出的 log
func debugLog(_ message: @autoclosure () -> String) {
    #if DEBUG
    print("[SquarePuzzle] \(message())")
    #endif
}

/// 連線診斷（開發版會顯示在主畫面下方）
enum Diagnostics {
    static var firebaseStatus = "尚未初始化"
    static var authStatus = "尚未登入"
    static var lastRankingResult = "排行榜：還沒有上傳紀錄"

    static func recordRanking(_ message: String) {
        lastRankingResult = message
        debugLog(message)
    }

    /// Firestore 錯誤翻成看得懂的原因
    static func describeFirestoreError(_ error: Error) -> String {
        let ns = error as NSError
        #if canImport(FirebaseFirestore)
        if ns.domain == FirestoreErrorDomain {
            switch ns.code {
            case 7:   // permissionDenied
                return "被安全規則或 App Check 擋下：請重新發布最新規則，並確認 App Check 對 Firestore 沒有強制執行（錯誤碼 7）"
            case 16:  // unauthenticated
                return "沒有登入（錯誤碼 16）"
            case 14:  // unavailable
                return "連不到伺服器，請檢查網路（錯誤碼 14）"
            case 5:   // notFound
                return "找不到資料庫：請確認 Firestore 已建立，ID 是 (default)（錯誤碼 5）"
            case 9:   // failedPrecondition
                return "需要建立索引：\(ns.localizedDescription)"
            default:
                break
            }
        }
        #endif
        return "\(ns.localizedDescription)（\(ns.domain) \(ns.code)）"
    }
}

enum FirebaseBootstrap {
    /// 是否已成功初始化 Firebase（沒有 GoogleService-Info.plist 時不初始化，避免閃退）
    private(set) static var isConfigured = false

    static func configureIfAvailable() {
        #if canImport(FirebaseCore)
        guard !isConfigured else { return }
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            Diagnostics.firebaseStatus = "❌ App 裡找不到 GoogleService-Info.plist"
            debugLog(Diagnostics.firebaseStatus)
            return
        }
        configureAppCheck()   // 一定要在 FirebaseApp.configure() 之前
        FirebaseApp.configure()   // 上面的 isConfigured 已確保只呼叫一次
        isConfigured = true
        let project = FirebaseApp.app()?.options.projectID ?? "?"
        Diagnostics.firebaseStatus = "✅ Firebase 已初始化（專案 \(project)）"
        debugLog(Diagnostics.firebaseStatus)
        #elseif canImport(FirebaseFirestore)
        Diagnostics.firebaseStatus = "❌ 有 Firestore 但無法 import FirebaseCore，請把 FirebaseCore 加進 target"
        debugLog(Diagnostics.firebaseStatus)
        #else
        Diagnostics.firebaseStatus = "❌ 沒有編譯到 Firebase SDK"
        debugLog(Diagnostics.firebaseStatus)
        #endif
    }

    // MARK: App Check：確認請求真的來自這個 App

    private static func configureAppCheck() {
        #if canImport(FirebaseAppCheck)
        #if DEBUG
        // 開發（含模擬器）：Debug provider。第一次執行時主控台會印出 debug token，
        // 要到 Firebase Console → App Check → 管理偵錯權杖 登記，否則啟用強制後會被擋。
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        // 正式版：App Attest（需要 App Attest entitlement）
        AppCheck.setAppCheckProviderFactory(SquareAppCheckProviderFactory())
        #endif
        #endif
    }

    // MARK: Auth：匿名登入

    /// 是否使用 Firebase Auth 的 uid 當玩家 id
    static var usesAuth: Bool {
        #if canImport(FirebaseAuth)
        return isConfigured
        #else
        return false
        #endif
    }

    /// 已登入就回傳 uid；還沒登入就匿名登入。失敗回傳 nil。
    static func signedInUserID() async -> String? {
        #if canImport(FirebaseAuth)
        guard isConfigured else { return nil }
        if let uid = Auth.auth().currentUser?.uid {
            Diagnostics.authStatus = "✅ 已匿名登入（\(uid.prefix(8))…）"
            return uid
        }
        do {
            let result = try await Auth.auth().signInAnonymously()
            Diagnostics.authStatus = "✅ 已匿名登入（\(result.user.uid.prefix(8))…）"
            debugLog(Diagnostics.authStatus)
            return result.user.uid
        } catch {
            Diagnostics.authStatus = "❌ 匿名登入失敗：\(describeAuthError(error))"
            debugLog(Diagnostics.authStatus)
            debugLog("完整錯誤：\(error as NSError)")
            return nil
        }
        #else
        return nil
        #endif
    }

    /// 把 Firebase Auth 的錯誤翻成看得懂的原因。
    /// 「An internal error has occurred」只是外層訊息，真正原因在 underlying error 的伺服器回應裡。
    static func describeAuthError(_ error: Error) -> String {
        let ns = error as NSError
        var detail = ns.localizedDescription
        var serverMessage = ""
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            if let response = underlying.userInfo["FIRAuthErrorUserInfoDeserializedResponseKey"] as? [String: Any],
               let message = response["message"] as? String {
                serverMessage = message
            } else {
                serverMessage = underlying.localizedDescription
            }
            detail = serverMessage
        }
        let text = (serverMessage + " " + ns.localizedDescription).uppercased()
        let hint: String
        if text.contains("CONFIGURATION_NOT_FOUND") {
            hint = "Console 的 Authentication 還沒按「開始使用」"
        } else if text.contains("OPERATION_NOT_ALLOWED") || text.contains("ADMIN_ONLY_OPERATION") || ns.code == 17006 {
            hint = "Authentication 沒有啟用「匿名」登入方式"
        } else if text.contains("APP_CHECK") || text.contains("APP CHECK") || text.contains("ATTESTATION") || text.contains("UNAUTHENTICATED") {
            hint = "App Check 擋下：這台裝置的偵錯權杖沒登記，或 Authentication 開了強制執行"
        } else if text.contains("API KEY") || text.contains("API_KEY") || text.contains("BLOCKED") || text.contains("IOS CLIENT APPLICATION") {
            hint = "API 金鑰有限制，擋下了這個 App"
        } else if ns.code == 17020 {
            hint = "網路連線失敗"
        } else {
            hint = "未知原因"
        }
        return "\(hint)（錯誤碼 \(ns.code)：\(detail)）"
    }

    static func makeConfigProvider() -> GameConfigProvider? {
        #if canImport(FirebaseRemoteConfig)
        return isConfigured ? FirebaseRemoteConfigProvider() : nil
        #else
        return nil
        #endif
    }

    static func makeRanking() -> RankingService? {
        #if canImport(FirebaseFirestore)
        return isConfigured ? FirestoreRankingService() : nil
        #else
        return nil
        #endif
    }

    static func makeScoreRanking() -> ScoreRankingService? {
        #if canImport(FirebaseFirestore)
        return isConfigured ? FirestoreScoreRankingService() : nil
        #else
        return nil
        #endif
    }
}

#if canImport(FirebaseRemoteConfig)
/// Remote Config：參數 key「game_config_v3」，值為 GameConfig 的 JSON（缺的欄位用預設值）。
/// 舊版的「game_config」「game_config_v2」（24 關）不再讀取，舊版 App 照樣讀自己的 key，互不影響。
final class FirebaseRemoteConfigProvider: GameConfigProvider {
    static let parameterKey = "game_config_v3"

    func fetchConfig() async -> GameConfig? {
        let remoteConfig = RemoteConfig.remoteConfig()
        #if DEBUG
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = 0   // 開發時每次都抓最新
        remoteConfig.configSettings = settings
        #endif
        do {
            _ = try await remoteConfig.fetchAndActivate()
        } catch {
            debugLog("Remote Config 抓取失敗：\(error)")
            return nil
        }
        let data = remoteConfig.configValue(forKey: Self.parameterKey).dataValue
        guard !data.isEmpty else {
            debugLog("Remote Config 沒有「\(Self.parameterKey)」參數，使用預設值")
            return nil
        }
        do {
            let config = try JSONDecoder().decode(GameConfig.self, from: data)
            debugLog("Remote Config 已取得 \(Self.parameterKey)（\(config.stages.count) 個階段），下次啟動生效")
            return config
        } catch {
            debugLog("\(Self.parameterKey) JSON 格式錯誤：\(error)")
            return nil
        }
    }
}
#endif

#if canImport(FirebaseAppCheck)
/// 正式版用 App Attest。nonisolated：Firebase 會在背景執行緒呼叫
nonisolated final class SquareAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        AppAttestProvider(app: app)
    }
}
#endif

#if canImport(FirebaseFirestore)
/// 動物拼拼排行榜（每個玩家只留最好的一次，文件 id = 自己的 uid）：
/// rankings/{version}/runs/{uid}
///     playerID, nickname, version, levelsCleared, levelCount, timeMs, hintsUsed, rankScore, updatedAt
/// - levelsCleared：正規遊戲（普通模式）過了幾關；= levelCount 就是全破，timeMs 是全破總時間
/// - hintsUsed：這次遊戲總共用了幾次提示（免費 + 看廣告）
/// - rankScore = levelsCleared × 10^13 −（全破才扣 hintsUsed × 10^10）− timeMs：越大越前面（單一欄位排序，不用建索引）
/// version = RankingVersion.current（關卡組 + 計分規則），改了任何一項就是新的排行榜
final class FirestoreRankingService: RankingService {
    private var db: Firestore { Firestore.firestore() }

    private func runs(_ version: String = RankingVersion.current) -> CollectionReference {
        db.collection("rankings").document(version).collection("runs")
    }

    private static func result(from data: [String: Any]) -> RunResult? {
        guard let cleared = data["levelsCleared"] as? Int, cleared > 0,
              let timeMs = data["timeMs"] as? Int, timeMs > 0,
              let count = data["levelCount"] as? Int, count > 0 else { return nil }
        let hints = data["hintsUsed"] as? Int ?? 0
        return RunResult(levelsCleared: cleared, totalMs: timeMs, levelCount: count, hintsUsed: hints)
    }

    func uploadRun(_ result: RunResult, version: String, nickname: String, playerID: String) async -> Bool {
        let ref = runs(version).document(playerID)
        let label = "動物拼拼"
        do {
            var best = result
            // 伺服器上已經有更好（或一樣）的成績：只在暱稱不同時更新暱稱，成績保留伺服器上的
            let snapshot = try await ref.getDocument()
            if let existing = snapshot.data(), let server = Self.result(from: existing), !result.isBetter(than: server) {
                if existing["nickname"] as? String == nickname { return true }
                best = server
            }
            let payload: [String: Any] = [
                "playerID": playerID,
                "nickname": nickname,
                "version": version,
                "levelsCleared": best.levelsCleared,
                "levelCount": best.levelCount,
                "timeMs": best.totalMs,
                "hintsUsed": min(max(best.hintsUsed, 0), RunResult.maxHints),
                "rankScore": best.rankScore,
                "updatedAt": FieldValue.serverTimestamp(),
            ]
            try await ref.setData(payload)
            Diagnostics.recordRanking("✅ \(label) 已上傳（\(best.displayText)）")
            return true
        } catch {
            Diagnostics.recordRanking("❌ \(label) 上傳失敗：\(Diagnostics.describeFirestoreError(error))")
            return false
        }
    }

    func fetchTopRuns(limit: Int) async -> [TimeRankEntry]? {
        do {
            let snapshot = try await runs()
                .order(by: "rankScore", descending: true)
                .limit(to: limit)
                .getDocuments()
            return snapshot.documents.compactMap { doc -> TimeRankEntry? in
                guard let result = Self.result(from: doc.data()) else { return nil }
                return TimeRankEntry(id: doc.documentID,
                                     nickname: PlayerProfile.nickname(for: doc.documentID),
                                     result: result)
            }
        } catch {
            Diagnostics.recordRanking("❌ 排行榜讀取失敗：\(Diagnostics.describeFirestoreError(error))")
            return nil
        }
    }

    func fetchRunRank(_ result: RunResult) async -> Int? {
        do {
            let snapshot = try await runs()
                .whereField("rankScore", isGreaterThan: result.rankScore)
                .count
                .getAggregation(source: .server)
            return snapshot.count.intValue + 1
        } catch {
            Diagnostics.recordRanking("❌ 名次查詢失敗：\(Diagnostics.describeFirestoreError(error))")
            return nil
        }
    }
}
#endif

#if canImport(FirebaseFirestore)
/// 分數排行榜（Match3、寶石旋轉；每個玩家只留最高分，文件 id = 自己的 uid）：
/// arcade/{board}/players/{uid}
///     playerID, nickname, board, score, updatedAt
/// board = ScoreBoard.rawValue（例：match3-v1），計分規則改了就換新的 id
final class FirestoreScoreRankingService: ScoreRankingService {
    private var db: Firestore { Firestore.firestore() }

    private func players(_ board: ScoreBoard) -> CollectionReference {
        db.collection("arcade").document(board.rawValue).collection("players")
    }

    func uploadScore(board: ScoreBoard, score: Int, nickname: String, playerID: String) async -> Bool {
        let ref = players(board).document(playerID)
        let label = "\(board.title) 分數"
        do {
            var payload: [String: Any] = [
                "playerID": playerID,
                "nickname": nickname,
                "board": board.rawValue,
                "score": score,
            ]
            // 伺服器上已經有更高（或一樣）的分數：只在暱稱不同時更新暱稱，分數保留伺服器上的
            let snapshot = try await ref.getDocument()
            if let existing = snapshot.data(), let serverScore = existing["score"] as? Int, serverScore >= score {
                if existing["nickname"] as? String == nickname { return true }
                payload["score"] = serverScore
            }
            payload["updatedAt"] = FieldValue.serverTimestamp()
            try await ref.setData(payload)
            Diagnostics.recordRanking("✅ \(label) 已上傳（\(payload["score"] as? Int ?? score)）")
            return true
        } catch {
            Diagnostics.recordRanking("❌ \(label) 上傳失敗：\(Diagnostics.describeFirestoreError(error))")
            return false
        }
    }

    func fetchTopScores(_ board: ScoreBoard, limit: Int) async -> [ScoreRankEntry]? {
        do {
            let snapshot = try await players(board)
                .order(by: "score", descending: true)
                .limit(to: limit)
                .getDocuments()
            return snapshot.documents.compactMap { doc -> ScoreRankEntry? in
                let d = doc.data()
                guard let score = d["score"] as? Int, score > 0 else { return nil }
                return ScoreRankEntry(id: doc.documentID,
                                      nickname: PlayerProfile.nickname(for: doc.documentID),
                                      score: score)
            }
        } catch {
            Diagnostics.recordRanking("❌ 排行榜讀取失敗：\(Diagnostics.describeFirestoreError(error))")
            return nil
        }
    }

    func fetchScoreRank(_ board: ScoreBoard, score: Int) async -> Int? {
        do {
            let snapshot = try await players(board)
                .whereField("score", isGreaterThan: score)
                .count
                .getAggregation(source: .server)
            return snapshot.count.intValue + 1
        } catch {
            Diagnostics.recordRanking("❌ 名次查詢失敗：\(Diagnostics.describeFirestoreError(error))")
            return nil
        }
    }
}
#endif
