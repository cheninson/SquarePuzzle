import UIKit
import KTCore

/// 平台入口：「打發時間」的遊戲目錄靠這個認得這款遊戲。
/// 這是整個模組唯一需要 public 的東西，其他型別維持預設（internal）就不會跟別款遊戲撞名。
/// 這款是 UIKit 寫的（不是 SpriteKit 場景），所以提供的是 makeViewController。
public enum Match3Game {
    public static let descriptor = GameDescriptor(
        id: "match3",
        title: "Match3",
        subtitle: "交換相鄰的圖示，三個連成一線就消除",
        emoji: "💎",
        exitButtonPosition: .bottomLeading,
        makeViewController: {
            Palette.elegant = false   // 打發時間：原本的淺色配色
            return Match3HostController(engine: GameEngine())
        }
    )

    /// 給其他 App（動物拼拼）嵌入用：不顯示 Match3 首頁，直接開始遊戲。
    /// - resume：true 從殘局繼續（沒有殘局就開新局）；false 清掉殘局、從第 1 關開始
    /// - tileImages：圖示改用這些圖片（例如動物頭貼），每關隨機挑 6 張；少於 6 張就用內建圖示
    /// - elegantTheme：典雅配色，淺色／深色跟著 App 外觀（打發時間維持原本的淺色）
    /// - homeButtonTitle：左上角改成 KTCore 的 HomeMenuButton（跟外層 App 一樣），並拿掉右上角的設定
    /// - untimed：不限時（簡單模式），沒有倒數、不會結束，也就不會呼叫 onGameOver
    /// - saveSlot：殘局分開存（例如簡單、普通各一份）
    /// - searchLimit：「尋找」一局可用幾次（nil 不限；換關不重置）
    /// - helpPage：右上角「？」新手教學的說明頁（開著時倒數暫停）；nil 不顯示按鈕
    /// - 遊戲裡的返回鍵、結果頁的返回呼叫 onExit；每局結束（時間到）呼叫 onGameOver(總分)
    /// - 離開、App 進背景時自動存殘局；這局結束就清掉
    /// 回傳的 view controller 有實作 GameHostControllable，離開前呼叫 hostWillExit() 收尾（存殘局、停音樂、停計時器）。
    @MainActor
    public static func makeEmbeddedViewController(resume: Bool,
                                                  tileImages: [UIImage] = [],
                                                  elegantTheme: Bool = false,
                                                  homeButtonTitle: String? = nil,
                                                  untimed: Bool = false,
                                                  saveSlot: String = "",
                                                  searchLimit: Int? = nil,
                                                  helpPage: (@MainActor (_ onClose: @escaping @MainActor () -> Void) -> UIViewController)? = nil,
                                                  onExit: @escaping @MainActor () -> Void,
                                                  onGameOver: @escaping @MainActor (_ score: Int) -> Void) -> UIViewController {
        Palette.elegant = elegantTheme   // 要在建立畫面之前設定
        let engine = GameEngine()
        engine.onExit = { MainActor.assumeIsolated { onExit() } }
        engine.onGameOver = { score in MainActor.assumeIsolated { onGameOver(score) } }
        engine.homeButtonTitle = homeButtonTitle
        engine.isUntimed = untimed
        engine.searchLimit = searchLimit   // 要在開局／還原之前設定
        engine.makeHelpPage = helpPage
        Match3SaveStore.slot = saveSlot   // 要在讀取殘局之前設定
        engine.artworkImages = tileImages   // 要在開局／還原之前設定

        var resumeTime: Double?
        if resume, let saved = Match3SaveStore.load(), engine.restore(saved.engine) {
            if engine.hasMetTargets() {
                engine.startNewGame(level: engine.level + 1)   // 存檔時已經過關：直接下一關（分數保留）
            } else {
                resumeTime = saved.timeRemaining
            }
        } else {
            Match3SaveStore.clear()
            engine.startNewGame(level: 1)
        }
        let game = GameViewController(engine: engine, resumeTimeRemaining: resumeTime)
        return Match3HostController(root: game)
    }

    /// 嵌入用：有沒有殘局（第幾關、目前分數）；saveSlot 跟開遊戲時傳的一樣
    public static func savedGame(saveSlot: String = "") -> SavedGameSummary? {
        Match3SaveStore.slot = saveSlot
        guard let saved = Match3SaveStore.load() else { return nil }
        return SavedGameSummary(level: saved.engine.level, score: saved.engine.score)
    }
}

/// 交給平台的最外層。真正的畫面（導覽控制器）放在裡面當子控制器，並固定成淺色：
/// 平台是深色介面，會把深色設定套在它拿到的那個 view controller 上，
/// 多包這一層，裡面的淺色設定才不會被蓋掉。
final class Match3HostController: UIViewController, GameHostControllable {
    private let nav: RootNavigationController

    convenience init(engine: GameEngine) {
        self.init(root: HomeViewController(engine: engine))
    }

    init(root: UIViewController) {
        let nav = RootNavigationController(rootViewController: root)
        nav.navigationBar.isHidden = true
        nav.overrideUserInterfaceStyle = Palette.interfaceStyle
        self.nav = nav
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.background
        addChild(nav)
        nav.view.frame = view.bounds
        nav.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(nav.view)
        nav.didMove(toParent: self)
    }

    func hostDidPause() { nav.hostDidPause() }
    func hostDidResume() { nav.hostDidResume() }
    func hostWillExit() { nav.hostWillExit() }
}
