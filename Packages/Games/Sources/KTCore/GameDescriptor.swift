import SpriteKit
import UIKit

/// 平台「返回目錄」按鈕放在畫面的哪個位置（挑一個不會擋到遊戲自己按鈕的角落）
public enum ExitButtonPosition {
    case topLeading, top, topTrailing
    case bottomLeading, bottom, bottomTrailing
}

/// 一款遊戲對平台的自我介紹。每款遊戲提供一個 descriptor，平台就能把它列進目錄並啟動。
public struct GameDescriptor: Identifiable {
    /// 唯一代號（英文小寫），例如 "magnifier"
    public let id: String
    /// 目錄上顯示的名稱
    public let title: String
    /// 一句話介紹
    public let subtitle: String
    /// 目錄卡片上的圖示（一個 emoji）
    public let emoji: String
    /// 平台的返回按鈕位置
    public let exitButtonPosition: ExitButtonPosition
    /// SpriteKit 遊戲：建立遊戲場景。每次從目錄進入遊戲都會呼叫一次，拿到全新的場景。
    /// （UIKit 遊戲這裡是 nil）
    public let makeScene: ((CGSize) -> SKScene)?
    /// UIKit 遊戲：建立遊戲的根 view controller。每次從目錄進入遊戲都會呼叫一次。
    /// （SpriteKit 遊戲這裡是 nil）
    public let makeViewController: (@MainActor () -> UIViewController)?

    public init(id: String,
                title: String,
                subtitle: String,
                emoji: String,
                exitButtonPosition: ExitButtonPosition = .topLeading,
                makeScene: @escaping (CGSize) -> SKScene) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.emoji = emoji
        self.exitButtonPosition = exitButtonPosition
        self.makeScene = makeScene
        self.makeViewController = nil
    }

    /// 用 UIKit（UIViewController）寫的遊戲用這個。
    /// 根 view controller 可以另外實作 `GameHostControllable`，配合平台暫停與離開。
    public init(id: String,
                title: String,
                subtitle: String,
                emoji: String,
                exitButtonPosition: ExitButtonPosition = .topLeading,
                makeViewController: @escaping @MainActor () -> UIViewController) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.emoji = emoji
        self.exitButtonPosition = exitButtonPosition
        self.makeScene = nil
        self.makeViewController = makeViewController
    }
}
