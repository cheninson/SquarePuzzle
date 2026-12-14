import SwiftUI
import UIKit
import KTCore

/// 平台入口：「打發時間」的遊戲目錄靠這個認得這款遊戲。
/// 寶石旋轉 = 原 SixTetris2 的「單軌模式」與「交錯軌道模式」，進入後再選模式。
/// 這款是 SwiftUI 寫的，所以用 makeViewController 包一層 UIHostingController。
public enum GemSpinGame {
    public static let descriptor = GameDescriptor(
        id: "gemspin",
        title: "寶石旋轉",
        subtitle: "轉動圓環軌道，三顆同色寶石相連就消除",
        emoji: "💠",
        exitButtonPosition: .top,
        makeViewController: {
            GemSpinStyle.elegant = false   // 打發時間：原本的深色配色
            return GemSpinHostController()
        }
    )

    /// 給其他 App（動物拼拼）嵌入用：直接進入指定模式（不顯示模式選單）。
    /// - resume：true 從這個模式的殘局繼續（沒有殘局就開新局）；false 清掉殘局、開新局
    /// - tileImages：每種珠子畫上一張圖（例如動物頭貼），有幾張就用幾種（最多 15 種）；空的就是原本的彩色珠子
    /// - matchCount：幾顆相連就消除（預設 3）
    /// - rings：可轉動的圈數（預設 5）
    /// - startCount / levelsPerExtra：動物版一開始幾種、每過幾關多一種（每局隨機挑動物）
    /// - savesProgress：false 不讀也不存殘局（測試用，不會動到正式的殘局）
    /// - collectionBase / collectionStep：每種要收集幾顆才過關（第 1 關幾顆、每關加幾顆）
    /// - elegantTheme：典雅配色，淺色／深色跟著 App 外觀（打發時間維持原本的深色）
    /// - homeButtonTitle：左上角改成 KTCore 的 HomeMenuButtonLabel（跟外層 App 一樣）
    /// - displayTitle：畫面上方的遊戲名稱（預設「寶石旋轉」）
    /// - untimed：不限時（簡單模式），沒有倒數、不會結束，也就不會呼叫 onGameOver
    /// - saveSlot：殘局分開存（例如簡單、普通各一份）
    /// - helpPage：右上角「？」新手教學的說明頁（開著時倒數暫停）；nil 不顯示按鈕
    /// - refillAvoidsMatches：消除後補上的珠子不會跟旁邊同色的連在一起（不會連鎖）
    /// - showsShuffle：棋盤下方顯示「隨機」按鈕（把場上全部重新隨機排，相鄰不同種）
    /// - shuffleLimit：「隨機」一局可用幾次（nil 不限；換關不重置）
    /// - 畫面上的「返回」呼叫 onExit；每局結束（時間到）呼叫 onGameOver(總分)
    /// - 離開、App 進背景時自動存殘局；這局結束就清掉
    /// 回傳的 view controller 有實作 GameHostControllable，離開前呼叫 hostWillExit() 收尾。
    @MainActor
    public static func makeEmbeddedViewController(mode: GemSpinMode,
                                                  resume: Bool,
                                                  tileImages: [UIImage] = [],
                                                  matchCount: Int = 3,
                                                  rings: Int = 5,
                                                  startCount: Int = 10,
                                                  levelsPerExtra: Int = 3,
                                                  savesProgress: Bool = true,
                                                  collectionBase: Int = 10,
                                                  collectionStep: Int = 2,
                                                  elegantTheme: Bool = false,
                                                  homeButtonTitle: String? = nil,
                                                  displayTitle: String? = nil,
                                                  untimed: Bool = false,
                                                  saveSlot: String = "",
                                                  helpPage: (@MainActor (_ onClose: @escaping @MainActor () -> Void) -> UIViewController)? = nil,
                                                  highScore: Int = 0,
                                                  refillAvoidsMatches: Bool = false,
                                                  showsShuffle: Bool = false,
                                                  shuffleLimit: Int? = nil,
                                                  onExit: @escaping @MainActor () -> Void,
                                                  onGameOver: @escaping @MainActor (_ score: Int) -> Void) -> UIViewController {
        GemSpinStyle.elegant = elegantTheme   // 要在建立畫面之前設定
        let controller = GemSpinHostController()
        controller.setHomeButtonTitle(homeButtonTitle)
        controller.configure(displayTitle: displayTitle, untimed: untimed, saveSlot: saveSlot)
        controller.setHelpPage(helpPage)
        controller.setHighScore(highScore)
        controller.setRefillAvoidsMatches(refillAvoidsMatches)
        controller.setShuffle(shows: showsShuffle, limit: shuffleLimit)   // 要在開局／還原之前設定
        controller.setShowsLevelClear(elegantTheme)   // 動物拼拼版：過關卡片跟動物消消一樣
        controller.startEmbedded(mode: mode, resume: resume, tileImages: tileImages, matchCount: matchCount,
                                 rings: rings, startCount: startCount, levelsPerExtra: levelsPerExtra,
                                 savesProgress: savesProgress,
                                 collectionBase: collectionBase, collectionStep: collectionStep,
                                 onExit: onExit, onGameOver: onGameOver)
        return controller
    }

    /// 嵌入用：這個模式有沒有殘局（第幾關、目前分數）；saveSlot 跟開遊戲時傳的一樣
    public static func savedGame(mode: GemSpinMode, saveSlot: String = "") -> SavedGameSummary? {
        guard let saved = GemSpinSaveStore.load(key: GemSpinSaveStore.key(for: mode, slot: saveSlot)) else { return nil }
        return SavedGameSummary(level: saved.level, score: saved.score)
    }
}

/// 對外公開的模式（打發時間版收錄的兩種）
public enum GemSpinMode: String, CaseIterable, Identifiable, Sendable {
    case singleRing
    case alternatingRings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .singleRing: return "單軌模式"
        case .alternatingRings: return "交錯軌道模式"
        }
    }

    public var detail: String {
        switch self {
        case .singleRing: return "每次轉動一條指定軌道"
        case .alternatingRings: return "五圈同步、相鄰軌道反向"
        }
    }

    var gameMode: GameMode {
        switch self {
        case .singleRing: return .singleRing
        case .alternatingRings: return .alternatingRings
        }
    }
}

/// 把 SwiftUI 的遊戲畫面交給平台，並轉達平台的暫停／恢復／離開。
final class GemSpinHostController: UIHostingController<GameView>, GameHostControllable {
    private let model: GameModel

    init() {
        let model = GameModel()
        self.model = model
        super.init(rootView: GameView(game: model))
        // 原本的配色是深色介面；典雅配色跟著 App 的淺色／深色
        overrideUserInterfaceStyle = GemSpinStyle.elegant ? .unspecified : .dark
        // 離開 App 時暫停倒數
        NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appWillResignActiveForTimer),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    func setHomeButtonTitle(_ title: String?) { model.homeButtonTitle = title }
    func setHighScore(_ score: Int) { model.highScore = score }
    func setRefillAvoidsMatches(_ on: Bool) { model.refillAvoidsMatches = on }
    /// 動物拼拼版：過關卡片＋每關開始的關卡任務卡片（都跟動物消消一樣）
    func setShowsLevelClear(_ on: Bool) {
        model.showsLevelClear = on
        model.showsLevelIntro = on
    }
    func setShuffle(shows: Bool, limit: Int?) {
        model.showsShuffle = shows
        model.shuffleLimit = limit.map { max(0, $0) }
    }

    /// 新手教學說明頁：開著的時候倒數暫停，關掉才繼續
    private var makeHelpPage: (@MainActor (_ onClose: @escaping @MainActor () -> Void) -> UIViewController)?
    func setHelpPage(_ make: (@MainActor (_ onClose: @escaping @MainActor () -> Void) -> UIViewController)?) {
        makeHelpPage = make
        model.onHelpRequest = make == nil ? nil : { [weak self] in self?.showHelp() }
    }

    private func showHelp() {
        guard let make = makeHelpPage, presentedViewController == nil else { return }
        model.isHelpOpen = true
        let page = make { [weak self] in
            self?.dismiss(animated: true) { self?.model.isHelpOpen = false }
        }
        present(page, animated: true)
    }

    /// 嵌入用：名稱、是否限時、殘局存在哪一份（要在 startEmbedded 之前）
    private var saveSlot = ""
    func configure(displayTitle: String?, untimed: Bool, saveSlot: String) {
        if let displayTitle { model.displayTitle = displayTitle }
        model.isUntimed = untimed
        self.saveSlot = saveSlot
    }

    @objc private func appWillResignActiveForTimer() { model.isAppInactive = true }
    @objc private func appDidBecomeActive() { model.isAppInactive = false }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func hostDidPause() { model.isHostPaused = true }
    func hostDidResume() { model.isHostPaused = false }
    func hostWillExit() {
        model.isHostPaused = false
        if model.isEmbedded {
            model.saveProgress()   // 嵌入時存殘局，不切回模式選單，只停掉倒數與背景工作
            model.stopAllTasks()
        } else {
            model.returnToMainMenu()   // 取消倒數與所有背景工作
        }
    }

    /// 嵌入用：設定回呼，從殘局繼續或直接開始指定模式
    func startEmbedded(mode: GemSpinMode,
                       resume: Bool,
                       tileImages: [UIImage],
                       matchCount: Int,
                       rings: Int,
                       startCount: Int,
                       levelsPerExtra: Int,
                       savesProgress: Bool,
                       collectionBase: Int,
                       collectionStep: Int,
                       onExit: @escaping @MainActor () -> Void,
                       onGameOver: @escaping @MainActor (_ score: Int) -> Void) {
        let key = GemSpinSaveStore.key(for: mode, slot: saveSlot)
        model.saveKey = savesProgress ? key : nil
        // 要在開局／還原之前設定（決定有幾種珠子、幾顆相連消除）
        model.artworkImages = Array(tileImages.prefix(OrbColor.allCases.count))
        model.minimumMatch = max(2, matchCount)
        model.ringSetting = min(max(rings, 2), 5)
        model.artworkStartCount = max(1, startCount)
        model.artworkLevelsPerExtra = max(1, levelsPerExtra)
        model.collectionBase = max(1, collectionBase)
        model.collectionStep = max(0, collectionStep)
        model.onExitRequest = { onExit() }
        model.onGameOver = { _, score in onGameOver(score) }
        if !savesProgress {
            model.startGame(mode: mode.gameMode)   // 測試：不讀也不清正式的殘局
        } else if resume, let saved = GemSpinSaveStore.load(key: key) {
            model.restore(saved, mode: mode.gameMode)
        } else {
            GemSpinSaveStore.clear(key: key)
            model.startGame(mode: mode.gameMode)
        }
        // App 進背景或被關掉前存殘局
        NotificationCenter.default.addObserver(self, selector: #selector(appWillResignActive),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    @objc private func appWillResignActive() {
        model.saveProgress()
    }
}
