import Foundation

/// 無廣告可播時保留一次待播資格，不累積多支廣告，也不在遊戲途中補播。
final class InterstitialCadence {
    private let defaults: UserDefaults
    private let key = "SquarePuzzle.ads.completedRoundsSinceInterstitial.v1"
    private let interval = 5

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isDue: Bool { defaults.integer(forKey: key) >= interval }

    func recordCompletedRound() {
        let count = max(0, defaults.integer(forKey: key))
        defaults.set(min(count, interval - 1) + 1, forKey: key)
    }

    /// 只有 SDK 確認廣告確實曝光才重新開始累計。
    func recordImpression() {
        defaults.set(0, forKey: key)
    }
}
