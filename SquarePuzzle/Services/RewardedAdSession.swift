enum RewardedAdResult {
    case earned, cancelled, unavailable
}

/// 每次播放獨立持有獎勵狀態；只結算一次，舊廣告回呼不會影響下一支廣告。
final class RewardedAdSession {
    private var earned = false
    private var completion: ((RewardedAdResult) -> Void)?

    init(completion: @escaping (RewardedAdResult) -> Void) {
        self.completion = completion
    }

    func earnReward() {
        guard completion != nil else { return }
        earned = true
    }

    func finish(failed: Bool) {
        guard let callback = completion else { return }
        completion = nil
        callback(earned ? .earned : (failed ? .unavailable : .cancelled))
    }
}
