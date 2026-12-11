import Foundation

enum AdConfiguration {
    // Debug 和模擬器一律使用 Google 官方測試單元。
    #if DEBUG || targetEnvironment(simulator)
    static let bannerID = "ca-app-pub-3940256099942544/2934735716"
    static let interstitialID = "ca-app-pub-3940256099942544/4411468910"
    static let rewardedID = "ca-app-pub-3940256099942544/1712485313"
    #else
    static let bannerID = "ca-app-pub-7608427471554069/6998497382"
    static let interstitialID = "ca-app-pub-7608427471554069/2665159846"
    static let rewardedID = "ca-app-pub-7608427471554069/5267272455"
    #endif

    static let bannerHeight: CGFloat = 50
    static let bannerSpacing: CGFloat = 8
    static let adLifetime: TimeInterval = 55 * 60
}
