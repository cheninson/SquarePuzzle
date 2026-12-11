import UIKit

/// SwiftUI App 的 App Delegate：Firebase 建議在這裡初始化，
/// 也讓 Firebase 不再警告「App Delegate does not conform to UIApplicationDelegate」。
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Services.bootstrap()        // Firebase、App Check、各項服務
        Feedback.shared.prepare()   // 在背景預先載入音效
        PremiumStore.shared.start() // 確認是否已購買完整版、監聽交易
        return true
    }
}
