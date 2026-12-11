import Foundation

/// 執行方式見 run-ad-tests.sh；使用獨立 defaults，不讀寫玩家存檔。
@main
struct InterstitialCadenceTests {
    static func main() {
        let suite = "SquarePuzzle.AdCadenceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let cadence = InterstitialCadence(defaults: defaults)
        precondition(!cadence.isDue, "新玩家不應立即看到插頁")
        for _ in 0..<4 { cadence.recordCompletedRound() }
        precondition(!cadence.isDue, "未完成五局不應播放插頁")

        // 模擬 app 重開：必須接續已完成的四局。
        let reopened = InterstitialCadence(defaults: defaults)
        reopened.recordCompletedRound()
        precondition(reopened.isDue, "第五局應取得播放資格")
        precondition(InterstitialCadence(defaults: defaults).isDue, "待播資格必須跨啟動保留")

        // 模擬離線或播放失敗：後續過關仍待播，但不排隊累積多支。
        for _ in 0..<12 { reopened.recordCompletedRound() }
        precondition(reopened.isDue, "無填充時不能遺失待播資格")
        reopened.recordImpression()
        precondition(!reopened.isDue, "實際曝光一次即清除待播資格")
        for _ in 0..<4 { reopened.recordCompletedRound() }
        precondition(!reopened.isDue, "曝光後應重新累計五局")
        reopened.recordCompletedRound()
        precondition(reopened.isDue, "下一個五局應再次取得播放資格")

        print("PASS: 前四局、第五局、重開保留、無填充保留、不堆積廣告、曝光後重新累計")

        var results: [RewardedAdResult] = []
        let earned = RewardedAdSession { results.append($0) }
        earned.earnReward()
        earned.earnReward()
        precondition(results.isEmpty, "廣告尚未關閉時不應更動畫面")
        earned.finish(failed: false)
        earned.finish(failed: false)
        precondition(results == [.earned], "重複回呼仍只能發一次獎勵")

        results = []
        let cancelled = RewardedAdSession { results.append($0) }
        cancelled.finish(failed: false)
        cancelled.earnReward()
        cancelled.finish(failed: false)
        precondition(results == [.cancelled], "提早關閉不可發獎勵，過期回呼也不可補發")

        results = []
        let failed = RewardedAdSession { results.append($0) }
        failed.finish(failed: true)
        precondition(results == [.unavailable], "播放失敗應可向玩家說明並重試")

        results = []
        let alreadyEarned = RewardedAdSession { results.append($0) }
        alreadyEarned.earnReward()
        alreadyEarned.finish(failed: true)
        precondition(results == [.earned], "SDK 已確認的獎勵不可因後續錯誤而遺失")
        print("PASS: 關閉後發獎勵、重複事件只發一次、取消不發獎勵、失敗不發獎勵、已取得獎勵不遺失")
    }
}
