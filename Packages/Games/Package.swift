// swift-tools-version: 5.9
import PackageDescription

// 動物消消（Match3）、動物轉轉（GemSpin）與共用元件（KTCore）。
// 2026-12-14 從「打發時間」（KillingTime/Packages/Games）複製進動物樂園，之後只在這裡維護，
// 跟打發時間各自獨立：改這裡不會影響打發時間，打發時間的修改也不會自動帶過來。
let package = Package(
    name: "Games",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "Match3", targets: ["Match3", "KTCore"]),
        .library(name: "GemSpin", targets: ["GemSpin", "KTCore"]),
    ],
    targets: [
        // 遊戲與 App 之間的共同介面（主畫面按鈕、殘局摘要…）
        .target(name: "KTCore"),
        // 有音樂、音效：sounds 資料夾一起包進模組，程式裡用 Bundle.module 取用
        .target(name: "Match3", dependencies: ["KTCore"], resources: [.copy("sounds")]),
        .target(name: "GemSpin", dependencies: ["KTCore"]),
    ]
)
