import SwiftUI

@main struct MyApp: App {
    /// Firebase 與音效在 AppDelegate 啟動時初始化
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .task {
                    // 背景：匿名登入、抓遠端設定（下次啟動生效）
                    await Services.refreshRemoteContent()
                }
        }
    }
}
