import CoreImage
import SpriteKit
import KTCore
import UIKit

/// SquarePuzzle（方塊拼圖）主場景，由 ContentView 以 SpriteView 全螢幕顯示。
/// 主畫面：三款遊戲（動物拼拼、Match3、寶石旋轉）、排行榜、設定（難度）。
/// Match3、寶石旋轉的原始碼在本專案的 Packages/Games，由 ArcadeGames 開啟。
/// - 下方：n×n 虛線方格盤面；上方：隨機分割的板塊，拖曳到盤面上有空間就吸附，填滿即過關
/// - 簡單：方向固定、不計時；普通（內部代號 hard）：可旋轉、計時。兩種都從空盤開始
/// - 正規遊戲：從 5×5 第 1 關一路玩到 10×10 最後一關，進度存在手機裡，可以繼續或重新開始
/// - 選關：提示每局一次（懲罰依方格大小）；超過 10 分鐘 + 懲罰時跳出選項
/// - 正規遊戲（闖關）：沒有時間上限，免費提示用完可看廣告拿（每關一次），每 10 分鐘問一次要不要提示
/// - 排行榜：闖關全破先比提示總數、再比總時間；沒全破比過到第幾關（RunResult）
/// 存檔 key：「CubePuzzle.progress.v3」「CubePuzzle.boards.v2」「CubePuzzle.settings.mode」
///          「SquarePuzzle.campaign.v1」「SquarePuzzle.history.v1」「SquarePuzzle.personalBests.v1」
final class GameScene: SKScene {
    private enum Phase {
        case mainMenu
        case levelSelect
        case history
        case playing
    }

    /// 這局是從哪裡進來的，決定過關後的選項
    private enum PlayContext {
        case campaign      // 開始／繼續遊戲（正規遊戲）：下一關、回主畫面
        case levelSelect   // 選擇關卡：再玩一次、回關卡選擇
        case replay        // 我的紀錄：再玩一次、回我的紀錄（不更新任何成績）
        case tutorial      // 新手教學關（5×5 3 塊）：不計時、不記錄、不排名
    }

    private var phase: Phase = .mainMenu
    private var playContext: PlayContext = .campaign
    private var mode: GameMode = GameSettings.savedMode ?? .hard
    private var levelIndex = 0
    /// 進行中的正規遊戲（playContext == .campaign 時才有）
    private var campaignRun: CampaignRun?
    /// 正在重玩的紀錄（nil 表示一般關卡）
    private var replayEntry: HistoryEntry?
    /// 重玩前的難度（重玩用當時的難度，離開時還原）
    private var modeBeforeReplay: GameMode?
    /// 新手教學關：5×5 3 塊，不在關卡清單裡，只有還沒看過（或在設定重看）教學時才會出現
    private static let tutorialLevel = LevelSpec(gridSize: 5, pieceCount: 3)
    private var level: LevelSpec {
        if playContext == .tutorial { return Self.tutorialLevel }
        return replayEntry?.level ?? LevelCatalog.levels[levelIndex]
    }
    private var n: Int { level.gridSize }
    private var rules: RoundRules { RoundRules(gridSize: n) }
    private var progress = Progress.load()
    private var boards = BoardStore.load()

    /// 目前這局的題目 id 與提示次數（會存進盤面存檔）
    private var puzzleID = UUID().uuidString
    private var hintCount = 0
    /// 第一次提示是在玩超過懲罰時間後才用的：不加時間
    private var hintPenaltyWaived = false
    /// 這局提示實際加的秒數：懲罰時間 − 提示當下已玩的時間（最少 0），所以早一秒、晚一秒提示，成績不會突然跳動
    private var hintPenaltyApplied: Double = 0
    /// 已經主動問過要不要提示
    private var hintOffered = false
    /// 闖關：已經提醒到第幾個 10 分鐘（不存檔；接著玩時從目前時間算起，不會一進來就跳）
    private var hintReminderSlot = 0
    /// 已超過「10 分鐘 + 提示懲罰」：這局成績固定為上限
    private var scoreCapped = false
    /// 這一局的電腦難度（普通模式才算；背景計算，算好前是 nil）
    private var roundDifficulty: RoundDifficulty?
    /// 新的一局先讓玩家看板塊、決定要不要玩：這時不能拖曳、不計時
    private var awaitingStart = false

    /// 我的紀錄畫面的資料
    private var historyEntries: [HistoryEntry] = []

    private var pieces: [PieceNode] = []
    private var occupancy: [Int?] = []
    /// 計時：用 update 累加，App 進背景（場景暫停）時不會算進去
    private var elapsed: TimeInterval = 0
    private var lastUpdateTime: TimeInterval?
    private var timerRunning = false
    private var shownSecond = -1

    private let menuLayer = SKNode()
    private let boardLayer = SKNode()
    private let hintLayer = SKNode()
    private let pieceLayer = SKNode()
    /// 開始前看不清楚的板塊放這裡（模糊），按下開始後搬回 pieceLayer
    private let hudLayer = SKNode()
    private let hudButtons = SKNode()
    private let preview = SKShapeNode()
    private let titleLabel = SKLabelNode(fontNamed: AppFont.semibold)
    private let infoLabel = SKLabelNode(fontNamed: AppFont.regular)
    private let timerLabel = SKLabelNode(fontNamed: AppFont.regular)
    private let banner = SKLabelNode(fontNamed: AppFont.semibold)

    private var activeButtons: [ButtonNode] = []
    private var pressedButton: ButtonNode?

    private var boardRect: CGRect = .zero
    private var cellSize: CGFloat = 0
    private var trayRect: CGRect = .zero
    private var didSetup = false
    private var isTransitioning = false
    /// Alert 或廣告顯示中：擋住觸控（確認視窗不停表）
    private var isModalActive = false
    /// 正在播獎勵廣告：只有這時候暫停計時
    private var isAdPlaying = false
    /// 正在購買／恢復購買（App Store 視窗開著）：也暫停計時
    private var isPurchasing = false
    /// 新手教學說明頁開著：暫停計時
    private var isHelpOpen = false
    private var resignObserver: NSObjectProtocol?
    private var premiumObserver: NSObjectProtocol?
    private var topZ: CGFloat = 10

    private struct Drag {
        let piece: PieceNode
        let touch: UITouch
        let start: CGPoint
        var offset: CGPoint = .zero
        var moved = false
        let fromOrigin: Cell?
    }
    private var drag: Drag?

    private let feedback = Feedback.shared

    /// 新手教學：第一次遊玩時一步一步帶（看完或略過後不再出現，可在設定重看）
    private enum TutorialStep {
        case drag     // 拖曳到盤面
        case rotate   // 點一下旋轉（簡單模式跳過）
        case finish   // 過關說明與提示按鈕
    }
    private var tutorialStep: TutorialStep?
    private let tutorialLayer = SKNode()
    /// 下方工具列「提示」按鈕的位置（教學最後一步指給玩家看）
    private var hintButtonPosition: CGPoint?
    /// 提示按鈕目前是不是顯示「不加時提示」（玩超過懲罰時間時要更新）
    private var hintButtonShowsFree = false
    /// 拖曳中上一次的預計落點（改變時輕震一下）
    private var lastSnapTarget: Cell?

    private let colorEasy = SKColor(red: 0.20, green: 0.55, blue: 0.42, alpha: 1)
    private let colorNormal = SKColor(red: 0.27, green: 0.40, blue: 0.78, alpha: 1)
    private let colorHard = SKColor(red: 0.66, green: 0.27, blue: 0.32, alpha: 1)
    private let colorCleared = SKColor(red: 0.22, green: 0.50, blue: 0.36, alpha: 1)
    private let colorOpen = SKColor(red: 0.24, green: 0.32, blue: 0.62, alpha: 1)
    private var colorLocked: SKColor { Theme.lockedButton }
    private var colorSecondary: SKColor { Theme.secondaryButton }

    // MARK: - 生命週期

    override func didMove(to view: SKView) {
        if !didSetup {
            setup()
            Task { await TimeRankingStore.shared.sync() }   // 上次沒傳成功的排行成績
        }
        if resignObserver == nil {
            resignObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                // queue: .main，所以可以安全地當作在 MainActor 上
                MainActor.assumeIsolated { self?.saveBoard() }
            }
        }
        if premiumObserver == nil {
            premiumObserver = NotificationCenter.default.addObserver(
                forName: PremiumStore.didChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                // 購買／恢復購買後：拿掉橫幅位置、提示不用看廣告
                MainActor.assumeIsolated { self?.layout() }
            }
        }
        layout()
        DispatchQueue.main.async { [weak self] in self?.layout() }
    }

    override func willMove(from view: SKView) {
        saveBoard()
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        if let premiumObserver { NotificationCenter.default.removeObserver(premiumObserver) }
        premiumObserver = nil
    }

    override func didChangeSize(_ oldSize: CGSize) {
        layout()
    }

    private func setup() {
        didSetup = true
        if LegacyCleanup.runOnce() {
            boards.removeAll(prefix: "bank/")   // 舊版題庫題目的盤面
            boards.save()
        }

        menuLayer.zPosition = 500
        boardLayer.zPosition = 0
        pieceLayer.zPosition = 10
        hudLayer.zPosition = 2000
        [menuLayer, boardLayer, pieceLayer, hudLayer].forEach(addChild)
        hintLayer.zPosition = 3
        addChild(hintLayer)

        preview.zPosition = 5
        preview.lineWidth = 0
        preview.isHidden = true
        addChild(preview)

        titleLabel.fontSize = 20
        titleLabel.verticalAlignmentMode = .center
        hudLayer.addChild(titleLabel)

        infoLabel.fontSize = 13
        infoLabel.verticalAlignmentMode = .center
        hudLayer.addChild(infoLabel)

        timerLabel.fontSize = 13
        timerLabel.verticalAlignmentMode = .center
        hudLayer.addChild(timerLabel)
        hudLayer.addChild(hudButtons)

        tutorialLayer.zPosition = 2500
        addChild(tutorialLayer)

        banner.fontSize = 30
        banner.verticalAlignmentMode = .center
        banner.zPosition = 3000
        banner.alpha = 0
        addChild(banner)
        applyTheme()
    }

    // MARK: - 外觀（淺色／深色）

    /// 固定存在的元件套用目前配色（其他畫面元素在 layout() 時依 Theme 重畫）
    private func applyTheme() {
        backgroundColor = Theme.background
        titleLabel.fontColor = Theme.text
        infoLabel.fontColor = Theme.text.withAlphaComponent(0.6)
        timerLabel.fontColor = Theme.highlight.withAlphaComponent(0.9)
        banner.fontColor = Theme.text
    }

    /// 外觀切換（設定或系統）時由 ContentView 呼叫：重新套色並重畫整個畫面
    func appearanceDidChange(isDark: Bool) {
        guard Theme.isDark != isDark || !didSetup else { return }
        Theme.isDark = isDark
        guard didSetup else { return }
        applyTheme()
        layout()
    }

    // MARK: - 畫面切換

    private func clearGame() {
        saveBoard()
        removeAction(forKey: "transition")
        removeAction(forKey: "reveal")
        isTransitioning = false
        drag = nil
        pieces.forEach { $0.removeFromParent() }
        pieces = []
        boardLayer.removeAllChildren()
        hintLayer.removeAllChildren()
        hintLayer.removeAllActions()
        hintLayer.alpha = 1
        preview.isHidden = true
        banner.removeAllActions()
        banner.alpha = 0
        tutorialStep = nil   // 中途離開：教學沒看完，下次開始遊戲會再出現
        clearTutorialNodes()
    }

    private func showMainMenu() {
        let apply = { [self] in
            clearGame()
            leaveReplay()
            phase = .mainMenu
            layout()
        }
        if case .mainMenu = phase { apply() } else { crossFade(apply) }
    }

    /// 離開重玩：還原原本的難度
    private func leaveReplay() {
        replayEntry = nil
        if let previous = modeBeforeReplay {
            mode = previous
            modeBeforeReplay = nil
        }
    }

    /// 還沒選過難度就先跳難度 alert，選完再繼續
    private func ensureMode(then action: @escaping () -> Void) {
        if GameSettings.savedMode != nil {
            action()
        } else {
            showDifficultyAlert(message: L("第一次遊玩，請先選擇難度（之後可以在「設定」更改）")) { action() }
        }
    }

    // MARK: - 正規遊戲（從 5×5 第 1 關開始）

    /// 目前難度有沒有玩到一半的正規遊戲（已經過了至少一關，或這一關已經開始拼）
    private func resumableRun() -> CampaignRun? {
        guard let run = CampaignStore.run(for: mode) else { return nil }
        let level = LevelCatalog.levels[run.levelIndex]
        let started = boards.board(forKey: run.boardKey(for: level))?.started == true
        return run.completedLevels > 0 || started ? run : nil
    }

    private func continueTapped() {
        ensureMode { [weak self] in
            guard let self else { return }
            // 新手教學關已移除：改成每個遊戲右上角的「？」說明頁
            self.continueCampaign()
        }
    }

    /// 開始或繼續正規遊戲（有玩到一半的進度就問要繼續還是重新開始）
    private func continueCampaign() {
        if let run = resumableRun() {
            askResumeCampaign(run)
        } else if let run = CampaignStore.run(for: mode) {
            resumeCampaign(run)    // 還沒開始拼：直接接著用
        } else {
            startNewCampaign()
        }
    }

    /// 上次的正規遊戲還沒玩完：繼續或重新開始
    private func askResumeCampaign(_ run: CampaignRun) {
        guard let presenter = topViewController() else {
            resumeCampaign(run)
            return
        }
        isModalActive = true
        let total = LevelCatalog.levels.count
        let current = LevelCatalog.levels[run.levelIndex]
        let pos = LevelCatalog.positionInStage(run.levelIndex)
        var message: String = L("上次玩到 %lld×%lld 第 %lld/%lld 關（總進度 %lld/%lld），累計 %@。",
                                current.gridSize, current.gridSize, pos.number, pos.total,
                                run.levelIndex + 1, total, TimeText.format(ms: run.totalMs))
        if run.mode.recordsTime {
            message += "\n" + L("剩 %lld 次提示。", run.hintsLeft)
        }
        message += "\n" + L("重新開始會清除這次的進度，從 5×5 第 1 關開始。")
        let alert = UIAlertController(title: L("繼續上次的遊戲？"), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("繼續遊戲"), style: .default) { [weak self] _ in
            self?.endModal()
            self?.resumeCampaign(run)
        })
        alert.addAction(UIAlertAction(title: L("重新開始"), style: .destructive) { [weak self] _ in
            self?.endModal()
            self?.startNewCampaign()
        })
        alert.addAction(UIAlertAction(title: L("取消"), style: .cancel) { [weak self] _ in self?.endModal() })
        presenter.present(alert, animated: true)
    }

    /// 清掉舊進度，從第 1 關開始
    private func startNewCampaign() {
        CampaignStore.clear(mode: mode)
        boards.removeAll(prefix: CampaignRun.boardPrefix(mode: mode))
        boards.save()
        let run = CampaignRun(mode: mode)
        CampaignStore.save(run)
        resumeCampaign(run)
    }

    private func resumeCampaign(_ run: CampaignRun) {
        campaignRun = run
        playContext = .campaign
        startGame(at: run.levelIndex)
    }

    private func levelSelectTapped() {
        ensureMode { [weak self] in self?.showLevelSelect() }
    }

    /// 設定：整頁的 view controller（難度、外觀、音效、震動、恢復購買、廣告隱私）
    private func settingsTapped() {
        guard let presenter = topViewController() else { return }
        isModalActive = true
        var diagnostics: [String] = []
        #if DEBUG
        let bests = TimeRankingStore.shared.bests
        diagnostics = [
            Diagnostics.firebaseStatus,
            Diagnostics.authStatus,
            "排行榜：最佳 \(bests.run?.displayText ?? "—")\(bests.pendingRun ? "（待上傳）" : "")",
            Diagnostics.lastRankingResult,
        ]
        #endif
        let controller = HostedScreen.settings(diagnostics: diagnostics) { [weak self] in
            guard let self else { return }
            self.endModal()
            // 套用設定頁的變更（難度、動物大頭等）
            if let saved = GameSettings.savedMode, self.modeBeforeReplay == nil { self.mode = saved }
            self.layout()
        }
        presenter.present(controller, animated: true)
    }

    /// 排行榜：整頁的 view controller
    private func leaderboardTapped() {
        guard let presenter = topViewController() else { return }
        isModalActive = true
        let controller = HostedScreen.leaderboard { [weak self] in self?.endModal() }
        presenter.present(controller, animated: true)
    }

    // MARK: - 其他遊戲（Match3、寶石旋轉）

    private func match3Tapped() { openArcade(.match3) }
    private func gemSpinTapped() { openArcade(.gemSpin) }

    /// 有殘局就先問要不要繼續，沒有就直接開新局
    private func openArcade(_ game: ArcadeGame) {
        // 還沒選過難度：先選（簡單 = 不限時、不計入排行榜）
        guard GameSettings.savedMode != nil else {
            // 等難度 alert 完全關掉再繼續
            ensureMode { DispatchQueue.main.async { [weak self] in self?.openArcade(game) } }
            return
        }
        guard let presenter = topViewController() else { return }
        isModalActive = true
        guard let saved = game.savedGame else {
            presentArcade(game, resume: false)
            return
        }
        let alert = ArcadeGames.resumeAlert(
            for: game, saved: saved,
            onChoice: { [weak self] resume in
                // 等 alert 完全關掉再開遊戲
                DispatchQueue.main.async { self?.presentArcade(game, resume: resume) }
            },
            onCancel: { [weak self] in self?.endModal() }
        )
        presenter.present(alert, animated: true)
    }

    private func presentArcade(_ game: ArcadeGame, resume: Bool) {
        guard let presenter = topViewController() else {
            endModal()
            return
        }
        let controller = game.makeViewController(resume: resume) { [weak self] in self?.arcadeClosed() }
        presenter.present(controller, animated: true)
    }

    #if DEBUG
    /// 開發版：寶石旋轉關卡測試（不計分、不存殘局）
    private func gemSpinTestTapped() {
        guard let presenter = topViewController() else { return }
        isModalActive = true
        presenter.present(ArcadeGames.gemSpinTestScreen { [weak self] in self?.endModal() }, animated: true)
    }
    #endif

    /// 新手教學說明頁（一整頁）：開著的時候不計時
    private func helpTapped() {
        guard let presenter = topViewController(), !isModalActive else { return }
        isModalActive = true
        isHelpOpen = true
        let page = HowToPlay.page(.animal) { [weak self, weak presenter] in
            presenter?.dismiss(animated: true) {
                self?.isHelpOpen = false
                self?.endModal()
            }
        }
        presenter.present(page, animated: true)
    }

    /// 從其他遊戲回來：恢復觸控、更新主畫面上的最高分
    private func arcadeClosed() {
        endModal()
        if case .mainMenu = phase { layout() }
    }

    /// 主畫面的難度按鈕：簡單 ⇄ 普通（三款遊戲共用）
    private func toggleModeTapped() {
        guard let current = GameSettings.savedMode else {
            showDifficultyAlert(message: L("第一次遊玩，請先選擇難度（之後可以在「設定」更改）"), onChosen: nil)
            return
        }
        let next: GameMode = current == .easy ? .hard : .easy
        GameSettings.savedMode = next
        mode = next
        feedback.play(.tap)
        layout()   // 按鈕文字、動物拼拼進度、另外兩款的殘局／最高分都跟著難度換
    }

    private func showDifficultyAlert(message: String, onChosen: (() -> Void)?) {
        guard let presenter = topViewController() else {
            // 沒有可以顯示 alert 的畫面時，用預設難度
            GameSettings.savedMode = mode
            onChosen?()
            return
        }
        isModalActive = true
        let details = GameMode.allCases.filter { !$0.detail.isEmpty }
            .map { L("%@：%@", $0.title, $0.detail) }.joined(separator: "\n")
        let alert = UIAlertController(title: L("選擇難度"), message: "\(message)\n\n\(details)", preferredStyle: .alert)
        for m in GameMode.allCases {
            let mark = GameSettings.savedMode == m ? "✓ " : ""
            alert.addAction(UIAlertAction(title: "\(mark)\(m.title)", style: .default) { [weak self] _ in
                guard let self else { return }
                self.endModal()
                self.mode = m
                GameSettings.savedMode = m
                if case .mainMenu = self.phase { self.layout() }
                onChosen?()
            })
        }
        alert.addAction(UIAlertAction(title: L("取消"), style: .cancel) { [weak self] _ in self?.endModal() })
        presenter.present(alert, animated: true)
    }

    private func showLevelSelect() {
        clearGame()
        leaveReplay()
        phase = .levelSelect
        layout()
    }

    private func startGame(at index: Int) {
        let apply = { [self] in
            clearGame()   // 先存好目前盤面，再切換
            leaveReplay()
            phase = .playing
            startLevel(index)
        }
        // 從主畫面（或選單）進遊戲：淡入淡出，跟其他遊戲、排行榜、設定的進場一樣
        if case .playing = phase { apply() } else { crossFade(apply) }
    }

    /// 畫面切換的淡入淡出：先拍下目前畫面，換好新畫面後讓舊畫面慢慢淡掉
    private func crossFade(duration: TimeInterval = 0.3, _ change: () -> Void) {
        guard let view, size.width > 0, let texture = view.texture(from: self) else {
            change()
            return
        }
        change()
        let snapshot = SKSpriteNode(texture: texture, size: size)
        snapshot.position = CGPoint(x: size.width / 2, y: size.height / 2)
        snapshot.zPosition = 100_000
        addChild(snapshot)
        snapshot.run(.sequence([.fadeOut(withDuration: duration), .removeFromParent()]))
    }

    // MARK: - 關卡

    /// 開始（或繼續）某一關。有存檔就還原原本的盤面；forceNew 則清掉存檔重新分割。
    private func startLevel(_ index: Int, forceNew: Bool = false, startImmediately: Bool = false) {
        clearGame()
        levelIndex = index
        if forceNew {
            removeStoredBoard()
        }

        var states: [SavedPiece]
        if let saved = storedBoard(), saved.pieces.count == level.pieceCount {
            states = saved.pieces
            elapsed = saved.elapsed
            hintCount = saved.hintCount
            hintPenaltyWaived = saved.hintPenaltyWaived
            // 舊存檔沒有實際懲罰秒數：照舊版規則（有提示、沒免除就是整段懲罰）
            hintPenaltyApplied = saved.hintPenaltySeconds
                ?? (saved.hintCount > 0 && !saved.hintPenaltyWaived ? rules.penaltySeconds : 0)
            hintOffered = saved.hintOffered
            hintReminderSlot = Int(saved.elapsed / CampaignRules.hintReminderSeconds)
            scoreCapped = saved.scoreCapped
            awaitingStart = !saved.started   // 已經開始玩但沒破關的，直接繼續
            puzzleID = saved.puzzleID ?? UUID().uuidString
        } else {
            states = replayEntry?.makeSavedPieces() ?? makeNewPieces()
            elapsed = 0
            hintCount = 0
            hintPenaltyWaived = false
            hintPenaltyApplied = 0
            hintOffered = false
            hintReminderSlot = 0
            scoreCapped = false
            awaitingStart = true             // 新的一局：先問要不要玩
            puzzleID = UUID().uuidString
        }
        if startImmediately { awaitingStart = false }
        let animals = AnimalRoster.assignments(existing: states.map(\.animalID))
        for i in states.indices {
            states[i].animalID = animals[i]
            if states[i].locked {
                // 預排板塊永遠固定在正解
                states[i].cells = states[i].solutionCells
                states[i].gridOrigin = states[i].solutionOrigin
            } else if !mode.allowsRotation, Set(states[i].cells) != Set(states[i].solutionCells) {
                // 簡單模式永遠是正解方向
                states[i].cells = states[i].solutionCells
                states[i].gridOrigin = nil
            }
        }

        pieces = states.enumerated().map { i, state in
            let piece = PieceNode(id: i, state: state)
            piece.zPosition = state.locked ? -1 : CGFloat(i)
            pieceLayer.addChild(piece)
            return piece
        }
        topZ = CGFloat(pieces.count)
        occupancy = Array(repeating: nil, count: n * n)
        for piece in pieces {
            guard let origin = piece.gridOrigin else { continue }
            if fits(piece, at: origin) {
                setOccupancy(piece, piece.pieceID)
            } else {
                piece.gridOrigin = nil
            }
        }

        lastUpdateTime = nil
        timerRunning = !awaitingStart
        shownSecond = -1
        if playContext == .tutorial { tutorialStep = .drag }
        computeRoundDifficulty()

        layout()
        saveBoard()
        scheduleAutoStart()

        for (i, piece) in pieces.enumerated() {
            piece.alpha = 0
            piece.run(.sequence([.wait(forDuration: 0.03 * Double(i)), .fadeIn(withDuration: 0.2)]))
        }
    }

    private func makeNewPieces() -> [SavedPiece] {
        let solutions = PuzzleGenerator.generate(gridSize: n, pieces: level.pieceCount,
                                                 minCells: LevelCatalog.minCells(gridSize: n),
                                                 // 教學關不套用大板塊規則
                                                 bigPieces: playContext == .tutorial ? nil
                                                     : LevelCatalog.bigPieceBands(for: level))
        let hueOffset = Double.random(in: 0..<1)
        let hues = (0..<solutions.count).map {
            (hueOffset + Double($0) / Double(solutions.count)).truncatingRemainder(dividingBy: 1)
        }.shuffled()

        // 兩種模式都從空盤開始，不預排板塊
        return solutions.enumerated().map { i, solution in
            // 簡單模式保留原本方向；普通模式隨機 0/90/180/270
            let turns = mode.allowsRotation ? Int.random(in: 0...3) : 0
            return SavedPiece(
                solutionCells: solution.cells,
                solutionOrigin: solution.origin,
                cells: PieceShape.rotated(solution.cells, times: turns),
                gridOrigin: nil,
                hinted: false,
                hue: hues[i],
                brightness: i % 2 == 0 ? 0.95 : 0.8,
                initialTurns: turns
            )
        }
    }

    /// 正規遊戲、重玩的盤面用自己的 key 存；選擇關卡照舊用「難度 + 關卡」
    private var specialBoardKey: String? {
        switch playContext {
        case .campaign: return campaignRun?.boardKey(for: level)
        case .replay: return replayEntry?.boardKey
        case .levelSelect, .tutorial: return nil
        }
    }

    /// 存目前盤面（過關轉場中不存，因為已經清掉了）
    private func saveBoard() {
        guard case .playing = phase, !pieces.isEmpty, !isTransitioning, playContext != .tutorial else { return }
        let board = SavedBoard(pieces: pieces.map(\.savedState), elapsed: elapsed,
                               puzzleID: puzzleID, hintCount: hintCount, started: !awaitingStart,
                               hintPenaltyWaived: hintPenaltyWaived, hintPenaltySeconds: hintPenaltyApplied,
                               hintOffered: hintOffered,
                               scoreCapped: scoreCapped)
        if let key = specialBoardKey {
            boards.set(board, forKey: key)
        } else {
            boards.set(board, mode: mode, level: level)
        }
        boards.save()
    }

    private func storedBoard() -> SavedBoard? {
        if playContext == .tutorial { return nil }   // 教學關不存盤面
        if let key = specialBoardKey { return boards.board(forKey: key) }
        return boards.board(mode: mode, level: level)
    }

    private func removeStoredBoard() {
        guard playContext != .tutorial else { return }
        if let key = specialBoardKey {
            boards.remove(forKey: key)
        } else {
            boards.remove(mode: mode, level: level)
        }
        boards.save()
    }

    /// 目前盤面的題目內容（正解 + 開局角度），存進「我的紀錄」用
    private func currentPuzzleContent() -> [PuzzlePiece] {
        pieces.map { PuzzlePiece(cells: $0.solutionCells, origin: $0.solutionOrigin, turns: $0.initialTurns) }
    }

    private func checkWin() {
        guard !isTransitioning, occupancy.allSatisfy({ $0 != nil }) else { return }
        if tutorialStep != nil { finishTutorial() }
        isTransitioning = true
        feedback.clear()
        if playContext == .tutorial {
            finishTutorialLevel()   // 教學關：不記錄、不排名
            return
        }
        finishRound(scoreCapped ? .clearedLate : .cleared)
    }

    /// 一局結束（過關、放棄、看結果）：算成績、記錄、顯示結果。呼叫前要先把 isTransitioning 設成 true。
    /// 成績：
    /// - 時間內拼完：時間 + 提示懲罰（玩超過懲罰時間才提示的不加），最多到上限
    /// - 放棄、超時（不管後來選哪個）：上限 = 10 分鐘 + 提示懲罰
    private func finishRound(_ outcome: RoundOutcome) {
        timerRunning = false
        AdMobService.shared.cadence.recordCompletedRound()
        AdMobService.shared.preload()

        let rules = self.rules
        let limitText = Self.format(ms: rules.limitMs)
        let elapsedMs = Int((elapsed * 1000).rounded())
        let penaltiesApply = self.penaltiesApply
        let penaltyMs = penaltiesApply && hintCount > 0 ? Int((hintPenaltyApplied * 1000).rounded()) : 0
        let rawMs = elapsedMs + penaltyMs
        // 簡單模式：沒有懲罰與上限，成績就是實際時間
        let scoreMs = !penaltiesApply ? rawMs : (outcome.isCapped ? rules.limitMs : min(rawMs, rules.limitMs))
        // 時間內完成（單局排行、個人最佳只算這種）
        let withinLimit = !penaltiesApply ? outcome == .cleared : (!outcome.isCapped && rawMs < rules.limitMs)
        let finishedLevel = level
        let finishedIndex = levelIndex
        let content = currentPuzzleContent()
        let hints = hintCount
        removeStoredBoard()   // 結束才清掉這關的存檔
        // 過關卡片：這關所有的動物（不重複，跟其他兩款一樣全部列出）、上方小標
        var cardAnimals: [String] = []
        for piece in pieces where !cardAnimals.contains(piece.animalID) {
            cardAnimals.append(piece.animalID)
        }
        let cardCaption = finishedLevel.title
        let cardIcon = withinLimit ? "checkmark.seal.fill" : (outcome == .clearedLate ? "clock.fill" : "flag.fill")
        let cardTitle = withinLimit ? L("過關！") : outcome.title

        // 闖關：放棄、超時就結束這次遊戲，不會進下一關
        if isRankedRun, outcome != .cleared {
            endRankedRun(outcome: outcome, caption: cardCaption, animals: cardAnimals,
                         content: content, scoreMs: scoreMs, hints: hints, gridSize: finishedLevel.gridSize)
            return
        }

        // 過關視窗只留重點：時間、新紀錄、正規遊戲累計（說明文字都省略）
        var lines: [String] = []
        if !penaltiesApply {
            lines.append(outcome == .cleared
                         ? L("時間 %@", Self.format(ms: scoreMs))
                         : L("已顯示答案"))
        } else if withinLimit {
            var line = L("成績 %@", Self.format(ms: scoreMs))
            if penaltyMs > 0 {
                line += L("（含提示 +%@）", Self.formatSeconds(hintPenaltyApplied))
            }
            lines.append(line)
        } else {
            lines.append(L("成績以上限 %@ 計", limitText))
        }

        // 重玩：不記錄任何成績
        if playContext == .replay {
            lines.append(L("重玩不更新成績"))
            banner.text = withinLimit ? L("✨ 完成 %@", Self.format(ms: scoreMs)) : Self.bannerText(for: outcome)
            celebrate(outcome)
            let summary = lines.joined(separator: "\n")
            runAfterCelebration { [weak self] in
                self?.showClearAlert(title: cardTitle, summary: summary, clearedIndex: finishedIndex, nextIndex: nil,
                                     icon: cardIcon, caption: cardCaption, animals: cardAnimals,
                                     celebrate: withinLimit)
            }
            return
        }

        // 一般關卡、正規遊戲：解鎖下一關、我的紀錄、排行榜
        let timed = mode.recordsTime && withinLimit
        progress.recordClear(finishedLevel, mode: mode, timeMs: timed ? scoreMs : nil, hints: hints)
        progress.save()
        PlayHistory.add(HistoryEntry(id: UUID(), playedAt: Date(), mode: mode, gridSize: finishedLevel.gridSize,
                                     pieces: content, scoreMs: scoreMs, hints: hints, outcome: outcome,
                                     fromCampaign: playContext == .campaign))
        RankingPreferences.lastLevelID = finishedLevel.id

        // 單局排行已經拿掉：排行只看闖關的「過到第幾關／全破總時間」（每過一關記一次）
        let rankedRun = isRankedRun

        let followingIndex: Int? = finishedIndex + 1 < LevelCatalog.levels.count ? finishedIndex + 1 : nil
        var title = cardTitle
        var icon = cardIcon
        banner.text = withinLimit ? L("✨ 完成 %@", Self.format(ms: scoreMs)) : Self.bannerText(for: outcome)
        var nextIndex: Int? = followingIndex
        var finishedCampaign = false

        if playContext == .campaign, var run = campaignRun {
            run.totalMs += scoreMs
            run.completedLevels += 1
            // 闖關排行：每過一關就記一次目前的成績（中途離開也有「過到第幾關」）
            let runRecord: (previous: RunResult?, isNewBest: Bool) = rankedRun
                ? TimeRankingStore.shared.recordRun(levelsCleared: run.completedLevels, totalMs: run.totalMs,
                                                    hintsUsed: run.hintsUsed)
                : (previous: nil, isNewBest: false)
            if let next = followingIndex {
                run.levelIndex = next
                let nextSize = LevelCatalog.levels[next].gridSize
                let stageUp = nextSize != finishedLevel.gridSize
                // 進到更大的方格：多送提示。先存好，中途離開也不會重複送
                var giftHints = 0
                if rankedRun && stageUp {
                    giftHints = CampaignRules.hintsPerNewStage
                    run.hintsLeft += giftHints
                }
                CampaignStore.save(run)
                campaignRun = run
                lines.append(L("累計 %@（%lld/%lld 關）",
                               Self.format(ms: run.totalMs), run.completedLevels, LevelCatalog.levels.count))
                if stageUp {
                    banner.text = L("🎉 進入 %lld×%lld", nextSize, nextSize)
                    lines.append(L("下一關進入 %lld×%lld", nextSize, nextSize))
                }
                if giftHints > 0 {
                    lines.append(L("💡 提示 +%lld（剩 %lld 次）", giftHints, run.hintsLeft))
                }
            } else {
                // 全破：記錄總時間，清掉這次的進度
                finishedCampaign = true
                nextIndex = nil
                CampaignStore.clear(mode: mode)
                boards.removeAll(prefix: CampaignRun.boardPrefix(mode: mode))
                boards.save()
                campaignRun = nil
                title = L("全部通關！")
                icon = "trophy.fill"
                banner.text = L("🎉 全部通關！")
                lines.append(L("總時間 %@", Self.format(ms: run.totalMs)))
                if rankedRun {
                    lines.append(L("共用了 %lld 次提示", run.hintsUsed))
                    if runRecord.isNewBest, runRecord.previous?.isComplete == true {
                        lines.append(L("🏆 全破新紀錄"))
                    } else if let previous = runRecord.previous, previous.isComplete, !runRecord.isNewBest {
                        lines.append(L("最佳 %@", previous.displayText))
                    }
                }
            }
        }
        updateInfoLabel()
        celebrate(outcome)

        let summary = lines.joined(separator: "\n")
        let showRanking = finishedCampaign && mode.recordsTime
        let alertTitle = title
        let alertIcon = icon
        let alertNext = nextIndex
        runAfterCelebration { [weak self] in
            self?.showClearAlert(title: alertTitle, summary: summary, clearedIndex: finishedIndex,
                                 nextIndex: alertNext, offerRanking: showRanking,
                                 icon: alertIcon, caption: cardCaption, animals: cardAnimals,
                                 celebrate: withinLimit)
        }
    }

    /// 闖關結束（放棄）：記錄這一局、清掉這次的進度，顯示「遊戲結束」卡片（重新開始／回主畫面）。
    /// 排行榜的成績（過到第幾關）在每次過關時已經記好了。
    private func endRankedRun(outcome: RoundOutcome, caption: String, animals: [String],
                              content: [PuzzlePiece], scoreMs: Int, hints: Int, gridSize: Int) {
        let run = campaignRun
        PlayHistory.add(HistoryEntry(id: UUID(), playedAt: Date(), mode: mode, gridSize: gridSize,
                                     pieces: content, scoreMs: scoreMs, hints: hints, outcome: outcome,
                                     fromCampaign: true))
        CampaignStore.clear(mode: mode)
        boards.removeAll(prefix: CampaignRun.boardPrefix(mode: mode))
        boards.save()
        campaignRun = nil
        banner.text = Self.bannerText(for: outcome)

        var lines: [String] = [L("已顯示答案")]
        let cleared = run?.completedLevels ?? 0
        if cleared > 0 {
            lines.append(L("這次過到第 %lld 關（累計 %@）", cleared, Self.format(ms: run?.totalMs ?? 0)))
            if let best = TimeRankingStore.shared.bests.run {
                lines.append(L("最佳 %@", best.displayText))
            }
        } else {
            lines.append(L("這次還沒有過關，不列入排行榜"))
        }
        let actions = [
            ClearCardAction(title: L("重新開始"), kind: .primary) { [weak self] in self?.startNewCampaign() },
            ClearCardAction(title: L("回主畫面"), kind: .cancel) { [weak self] in self?.showMainMenu() },
        ]
        runAfterCelebration { [weak self] in
            self?.presentResultCard(icon: outcome == .timedOut ? "clock.fill" : "flag.fill",
                                    caption: caption, title: L("遊戲結束"), lines: lines, animals: animals,
                                    celebrate: false, actions: actions)
        }
    }

    private static func bannerText(for outcome: RoundOutcome) -> String {
        switch outcome {
        case .cleared: return L("✨ 完成！")
        case .clearedLate: return L("✨ 完成（超時）")
        case .gaveUp: return L("🏳 放棄")
        case .revealed: return L("👀 看結果")
        case .timedOut: return L("⏰ 超時")
        }
    }

    private func celebrate(_ outcome: RoundOutcome) {
        // 盤面上的大字不再顯示：結果改在過關卡片上（跟其他兩款一樣）
        guard outcome == .cleared || outcome == .clearedLate else { return }
        for (i, piece) in pieces.enumerated() {
            piece.run(.sequence([
                .wait(forDuration: 0.02 * Double(i)),
                .scale(to: 1.08, duration: 0.1),
                .scale(to: 1.0, duration: 0.12),
            ]))
        }
    }

    private func runAfterCelebration(_ action: @escaping () -> Void) {
        run(.sequence([
            .wait(forDuration: 0.6),
            .run { [weak self] in
                self?.banner.run(.fadeOut(withDuration: 0.25))
                action()
            },
        ]), withKey: "transition")
    }

    /// 一局結束後的選項：
    /// - 正規遊戲：下一關、回主畫面（全破時可以直接看排行榜）
    /// - 選擇關卡：再玩一次、回關卡選擇
    /// - 重玩紀錄：再玩一次、回我的紀錄
    private func showClearAlert(title: String, summary: String, clearedIndex: Int, nextIndex: Int?,
                                offerRanking: Bool = false,
                                icon: String = "checkmark.seal.fill", caption: String = "",
                                animals: [String] = [], celebrate: Bool = true) {
        var actions: [(String, UIAlertAction.Style, () -> Void)] = []
        switch playContext {
        case .campaign:
            if let next = nextIndex {
                actions.append((L("下一關"), .default, { [weak self] in self?.startGame(at: next) }))
            }
            if offerRanking {
                actions.append((L("看排行榜"), .default, { [weak self] in
                    self?.showMainMenu()
                    self?.leaderboardTapped()
                }))
            }
            actions.append((L("回主畫面"), .cancel, { [weak self] in self?.showMainMenu() }))
        case .levelSelect:
            actions.append((L("再玩一次"), .default, { [weak self] in self?.startGame(at: clearedIndex) }))
            actions.append((L("回關卡選擇"), .cancel, { [weak self] in self?.showLevelSelect() }))
        case .replay:
            if let entry = replayEntry {
                actions.append((L("再玩一次"), .default, { [weak self] in self?.startReplay(entry) }))
            }
            actions.append((L("回我的紀錄"), .cancel, { [weak self] in self?.showHistory() }))
        case .tutorial:
            actions.append((L("回主畫面"), .cancel, { [weak self] in self?.showMainMenu() }))
        }

        // 過關卡片（跟動物消消、動物轉轉一樣）：第一個選項是主要按鈕，取消類放最後
        var usedPrimary = false
        let cardActions: [ClearCardAction] = actions.map { name, style, handler in
            let kind: ClearCardAction.Kind
            if style == .cancel {
                kind = .cancel
            } else if !usedPrimary {
                kind = .primary
                usedPrimary = true
            } else {
                kind = .secondary
            }
            return ClearCardAction(title: name, kind: kind, handler: handler)
        }
        let lines = summary.isEmpty ? [] : summary.components(separatedBy: "\n")
        // 正規遊戲還有下一關：不給按鈕，點一下或 3 秒後直接進下一關（跟其他兩款一樣）
        let autoNext = playContext == .campaign && nextIndex != nil && !offerRanking
        presentResultCard(icon: icon, caption: caption, title: title, lines: lines, animals: animals,
                          celebrate: celebrate, actions: cardActions, autoContinue: autoNext)
    }

    /// 顯示結果卡片（過關、遊戲結束）；選了選項先關卡片、視情況播插頁廣告，再執行
    private func presentResultCard(icon: String, caption: String, title: String, lines: [String], animals: [String],
                                   celebrate: Bool, actions cardActions: [ClearCardAction],
                                   autoContinue: Bool = false) {
        guard let presenter = topViewController() else {
            if let action = cardActions.first?.handler { continueAfterClear(action) }
            return
        }
        isModalActive = true
        let card = ClearCard.make(icon: icon, caption: caption, title: title, lines: lines, animals: animals,
                                  celebrate: celebrate, actions: cardActions,
                                  autoContinue: autoContinue) { [weak self, weak presenter] action in
            // 先完成卡片的關閉，避免廣告與下一個畫面搶同一個 presenter。
            presenter?.dismiss(animated: true) {
                self?.continueAfterClear(action.handler)
            }
        }
        presenter.present(card, animated: true)
    }

    private func continueAfterClear(_ action: @escaping () -> Void) {
        isModalActive = true
        AdMobService.shared.showInterstitialIfDue { [weak self] in
            guard let self else { return }
            self.endModal()
            action()
        }
    }

    /// 例：0:42.3（超過 1 小時：1:02:05）
    private static func format(ms: Int) -> String {
        TimeText.format(ms: ms)
    }

    /// 例：0:42（計時中顯示用）
    private static func formatSeconds(_ t: TimeInterval) -> String {
        let s = max(0, Int(t))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    override func update(_ currentTime: TimeInterval) {
        defer { lastUpdateTime = currentTime }
        // 確認視窗、提示詢問等 alert 出現時照樣計時；只有播廣告、廣告同意畫面、第一次的教學不計時
        guard case .playing = phase, timerRunning, !isTransitioning, !isAdPlaying, !isPurchasing,
              !AdMobService.shared.isGatheringConsent, !isHelpOpen,
              tutorialStep == nil else { return }
        if let last = lastUpdateTime {
            let delta = currentTime - last
            if delta > 0 && delta < 0.5 { elapsed += delta } // 跳過背景回來的大間隔
        }
        let second = Int(elapsed)
        if second != shownSecond {
            shownSecond = second
            updateInfoLabel()
            checkTimeTriggers()
        }
    }

    /// 每秒檢查：
    /// - 闖關：每玩 10 分鐘（這關還沒提示過）問一次要不要提示；沒有時間上限
    /// - 選關：玩超過提示懲罰時間 → 主動問要不要提示（這時提示不加時間）；超過「10 分鐘 + 懲罰」→ 跳出三個選項
    /// 拖曳中先不打斷，放開後下一秒再跳。
    private func checkTimeTriggers() {
        guard case .playing = phase, !awaitingStart, !isTransitioning, !isModalActive,
              drag == nil, pressedButton == nil, tutorialStep == nil else { return }
        if isRankedRun {
            // 闖關：每 10 分鐘問一次（這關用過提示就不再問）
            let slot = Int(elapsed / CampaignRules.hintReminderSeconds)
            if slot > hintReminderSlot {
                hintReminderSlot = slot
                if hintCount == 0 && hasUnhintedPieces { showRankedHintReminder() }
            }
            return
        }
        guard penaltiesApply else { return }   // 簡單模式沒有超時、也不主動問提示
        let rules = self.rules
        if !scoreCapped && elapsed >= rules.limitSeconds {
            showTimeoutAlert()
            return
        }
        if hintCount == 0 && !hintOffered && !scoreCapped && elapsed >= rules.penaltySeconds {
            showHintOffer()
            return
        }
        // 提示按鈕要從「提示」變成「不加時提示」
        if hintCount == 0 && hintIsPenaltyFree != hintButtonShowsFree {
            layout()
        }
    }

    private func updateInfoLabel() {
        let rules = self.rules
        var timer = "⏱ \(Self.formatSeconds(elapsed))"
        if !penaltiesApply {
            // 簡單模式不顯示懲罰
        } else if scoreCapped {
            timer += L("  成績以 %@ 計", Self.format(ms: rules.limitMs))
        } else if hintCount > 0 {
            timer += hintPenaltyApplied > 0 ? L("  提示 +%@", Self.formatSeconds(hintPenaltyApplied)) : L("  提示不加時間")
        }

        if playContext == .tutorial {
            titleLabel.text = L("新手教學 · %lld × %lld", n, n)
            infoLabel.text = L("%lld 塊 · 不計時、不列入紀錄", level.pieceCount)
            timerLabel.text = ""
            return
        }

        if let entry = replayEntry {
            titleLabel.text = L("重玩 · %@ · %lld × %lld", entry.mode.title, n, n)
            infoLabel.text = L("%lld 塊 · 重玩不會更新線上成績", level.pieceCount)
            timerLabel.text = timer
            return
        }

        let pos = LevelCatalog.positionInStage(levelIndex)
        titleLabel.text = "\(mode.title) · \(n) × \(n)"
        var info = L("第 %lld/%lld 關 · %lld 塊", pos.number, pos.total, level.pieceCount)
        if playContext == .campaign, let run = campaignRun {
            info += L(" · 總進度 %lld/%lld", levelIndex + 1, LevelCatalog.levels.count)
            if isRankedRun {
                // 闖關：沒有時間上限；顯示剩下的免費提示與已用的提示總數
                info += L(" · 💡 剩 %lld · 已用 %lld", run.hintsLeft, run.hintsUsed)
            }
            timer += L("  累計 %@", Self.formatSeconds(Double(run.totalMs) / 1000))
        } else if !mode.recordsTime {
            timer += L("  簡單模式不計入排行榜")
        } else {
            timer += L("  選關不計入排行榜")
        }
        infoLabel.text = info
        timerLabel.text = timer
    }

    // MARK: - 版面

    private func layout() {
        guard didSetup, size.width > 0, size.height > 0 else { return }
        menuLayer.removeAllChildren()
        hudButtons.removeAllChildren()
        activeButtons = []
        pressedButton = nil

        switch phase {
        case .mainMenu:
            hudLayer.isHidden = true
            buildMainMenu()
        case .levelSelect:
            hudLayer.isHidden = true
            buildLevelSelect()
        case .history:
            hudLayer.isHidden = true
            buildHistoryList()
        case .playing:
            hudLayer.isHidden = false
            layoutGame()
        }
    }

    private var insets: UIEdgeInsets {
        var result = view?.window?.safeAreaInsets ?? view?.safeAreaInsets ?? .zero
        if PremiumAccess.showsAds {
            result.bottom += AdConfiguration.bannerHeight + AdConfiguration.bannerSpacing
        }
        return result
    }

    /// 寬螢幕版面（iPad 橫向）：畫面明顯比較寬、而且夠寬時，盤面和待放區左右並排
    private var isWideLayout: Bool { size.width > size.height * 1.15 && size.width >= 700 }

    /// 折疊螢幕（iPhone Duo）的摺痕位置（scene 座標）；不是折疊螢幕或沒有展開時是 nil。
    /// 用 includeInactive：完全攤平時摺痕也會回報（只是不啟用），版面不會因為折一點點就跳動。
    private var foldRect: CGRect? {
        guard let view else { return nil }
        if #available(iOS 27.1, *) {
            let regions = view.reservedRegions(kind: .division, options: .includeInactive)
            guard let region = regions.first else { return nil }
            let frame = region.frame
            // UIKit（左上原點、y 向下）→ SpriteKit scene（左下原點、y 向上）
            let a = convertPoint(fromView: CGPoint(x: frame.minX, y: frame.minY))
            let b = convertPoint(fromView: CGPoint(x: frame.maxX, y: frame.maxY))
            var rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            // 攤平時摺痕寬度可能是 0：至少預留 40pt（半折時系統回報的寬度）
            let minThickness: CGFloat = 40
            if rect.width >= rect.height {
                if rect.height < minThickness { rect = rect.insetBy(dx: 0, dy: (rect.height - minThickness) / 2) }
            } else {
                if rect.width < minThickness { rect = rect.insetBy(dx: (rect.width - minThickness) / 2, dy: 0) }
            }
            return rect
        }
        return nil
    }

    private func addButton(_ button: ButtonNode, to parent: SKNode, at position: CGPoint) {
        button.position = position
        parent.addChild(button)
        activeButtons.append(button)
    }

    @discardableResult
    private func addLabel(_ text: String, size fontSize: CGFloat, at position: CGPoint,
                          alpha: CGFloat = 1, align: SKLabelHorizontalAlignmentMode = .center,
                          bold: Bool = true) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: bold ? AppFont.semibold : AppFont.regular)
        label.text = text
        label.fontSize = fontSize
        label.fontColor = Theme.text.withAlphaComponent(alpha)
        label.horizontalAlignmentMode = align
        label.verticalAlignmentMode = .center
        label.position = position
        menuLayer.addChild(label)
        return label
    }

    private func buildMainMenu() {
        let availableWidth = size.width - insets.left - insets.right
        let safeHeight = size.height - insets.top - insets.bottom
        let contentHeight = min(safeHeight - 12, 820)
        let bottom = insets.bottom + (safeHeight - contentHeight) / 2
        let top = bottom + contentHeight
        let centerX = insets.left + availableWidth / 2
        let wide = isWideLayout && foldRect == nil
        let scale = min(1, contentHeight / 700)
        let width = min(wide ? availableWidth * 0.44 - 24 : availableWidth - 40, wide ? 450 : 470)
        let gameX = wide ? centerX + min(availableWidth * 0.235, 270) : centerX
        let brandX = wide ? centerX - min(availableWidth * 0.235, 270) : centerX
        let total = LevelCatalog.levels.count
        menuLayer.addChild(PlaygroundArtwork.backdrop(size: size))

        // Small utility controls stay clear of the logo and keep a 44pt touch target.
        let settings = PlaygroundArtwork.utilityButton(size: CGSize(width: 44, height: 44),
                                                         title: "", symbol: "gearshape") { [weak self] in
            self?.settingsTapped()
        }
        settings.accessibilityLabel = L("設定")
        addButton(settings, to: menuLayer,
                  at: CGPoint(x: insets.left + availableWidth - 42, y: top - 24))
        if PremiumAccess.showsAds {
            let removeAds = PlaygroundArtwork.utilityButton(size: CGSize(width: 112, height: 44),
                                                             title: L("免廣告"), symbol: "sparkles") { [weak self] in
                self?.showRemoveAdsPrompt()
            }
            addButton(removeAds, to: menuLayer,
                      at: CGPoint(x: insets.left + 76, y: top - 24))
        }

        let cardHeight = min(110, contentHeight * (wide ? 0.19 : 0.132))
        let cardStep = cardHeight + 12 * scale
        #if DEBUG
        let footerY = bottom + 44
        #else
        let footerY = bottom + 28
        #endif
        let sectionY = wide ? bottom + contentHeight * 0.84
            : footerY + 22 + 60 * scale + 3 * cardHeight
        let titleY = wide ? bottom + contentHeight * 0.39 : sectionY + 60 * scale
        let logoBottom = titleY + 25 * scale
        let logoTop = top - 52
        let logoHeight = wide ? contentHeight * 0.38 : max(20, logoTop - logoBottom)
        let texture = PlaygroundArtwork.logoTexture
        let aspect = texture.size().width / max(1, texture.size().height)
        let logoWidth = min(width * (wide ? 0.95 : 0.82), logoHeight * aspect)
        let logo = SKSpriteNode(texture: texture,
                                size: CGSize(width: logoWidth, height: logoWidth / aspect))
        logo.position = CGPoint(x: brandX, y: wide ? bottom + contentHeight * 0.64 : (logoBottom + logoTop) / 2)
        menuLayer.addChild(logo)

        let title = addLabel(L("動物遊樂園"), size: (wide ? 36 : 32) * scale,
                             at: CGPoint(x: brandX, y: titleY))
        if title.frame.width > width { title.fontSize *= width / title.frame.width }
        addLabel(L("拼一拼、消一消、轉一轉"), size: 14 * scale,
                 at: CGPoint(x: brandX, y: titleY - 32 * scale), alpha: 0.6, bold: false)
        if wide {
            let english = addLabel("ANIMAL PLAYGROUND", size: 10,
                                   at: CGPoint(x: brandX, y: titleY - 66 * scale), bold: false)
            english.fontColor = Theme.accent
        }

        // Three equally prominent cards, each with its own illustration and color.
        let section = PlaygroundArtwork.label(L("今天想玩哪一款？"), size: 14 * scale,
                                              color: Theme.text, width: width * 0.65, bold: true)
        section.position = CGPoint(x: gameX - width / 2 + 4, y: sectionY)
        menuLayer.addChild(section)
        // 右邊：目前難度，點一下切換簡單／普通（還沒選過就跳選難度）
        let modeText = GameSettings.savedMode.map { L("%@模式", $0.title) } ?? L("選擇難度")
        let modeSize = CGSize(width: 108, height: 30)
        let modeButton = PlaygroundArtwork.utilityButton(size: modeSize, title: modeText,
                                                         symbol: "arrow.left.arrow.right") { [weak self] in
            self?.toggleModeTapped()
        }
        modeButton.accessibilityLabel = GameSettings.savedMode == nil
            ? modeText : L("%@，點一下切換難度", modeText)
        addButton(modeButton, to: menuLayer,
                  at: CGPoint(x: gameX + width / 2 - modeSize.width / 2, y: sectionY))

        let run = GameSettings.savedMode != nil ? resumableRun() : nil
        let puzzleStatus: String?
        if let run {
            puzzleStatus = L("繼續 · 第 %lld / %lld 關 · 累計 %@", run.levelIndex + 1, total,
                             TimeText.format(ms: run.totalMs))
        } else if let mode = GameSettings.savedMode {
            puzzleStatus = L("已完成 %lld / %lld 關", progress.clearedCount(mode: mode), total)
        } else {
            puzzleStatus = nil
        }
        func arcadeStatus(_ game: ArcadeGame) -> String? {
            if let saved = game.savedGame { return L("繼續 · 第 %lld 關", saved.level) }
            // Easy mode is untimed and does not record scores.
            guard !ArcadeGame.isEasy else { return nil }
            return ScoreRankingStore.shared.best(game.scoreBoard).map { L("最高分 %@", $0.formatted()) }
        }
        let games: [(PlaygroundArtwork.Game, String, String, String?, () -> Void)] = [
            (.puzzle, L("動物拼拼"), L("轉動拼塊，填滿每一格"), puzzleStatus,
             { [weak self] in self?.continueTapped() }),
            (.pop, L("動物消消"), L("三個連成一線就消除"), arcadeStatus(.match3),
             { [weak self] in self?.match3Tapped() }),
            (.spin, L("動物轉轉"), L("轉動軌道，兩隻相連就消除"), arcadeStatus(.gemSpin),
             { [weak self] in self?.gemSpinTapped() }),
        ]
        let firstY = sectionY - 22 * scale - cardHeight / 2
        for (index, game) in games.enumerated() {
            let button = PlaygroundArtwork.gameButton(size: CGSize(width: width, height: cardHeight),
                                                      title: game.1, detail: game.2, status: game.3,
                                                      game: game.0, action: game.4)
            addButton(button, to: menuLayer,
                      at: CGPoint(x: gameX, y: firstY - CGFloat(index) * cardStep))
        }

        let rankingY = firstY - 2 * cardStep - cardHeight / 2 - 14 * scale - 22
        let leaderboard = PlaygroundArtwork.utilityButton(size: CGSize(width: width, height: 44),
                                                           title: L("排行榜"), symbol: "trophy") { [weak self] in
            self?.leaderboardTapped()
        }
        let chevron = BrandArtwork.symbol("chevron.right", size: 12, color: Theme.muted)
        chevron.position.x = width / 2 - 23
        leaderboard.addChild(chevron)
        addButton(leaderboard, to: menuLayer, at: CGPoint(x: gameX, y: rankingY))

        #if DEBUG
        let test = ButtonNode(size: CGSize(width: 150, height: 26), title: "🧪 動物轉轉關卡測試",
                              fill: .clear, titleSize: 10, titleColor: Theme.muted,
                              borderColor: .clear) { [weak self] in self?.gemSpinTestTapped() }
        addButton(test, to: menuLayer, at: CGPoint(x: centerX, y: bottom + 2))
        #endif
    }

    private func buildLevelSelect() {
        let W = size.width, H = size.height
        let top = H - insets.top
        let centerX = insets.left + (W - insets.left - insets.right) / 2
        let headingX = max(centerX, (insets.left + 18 + 84 + 12 + W - insets.right - 16) / 2)

        let heading = addLabel(L("選擇關卡 · %@", mode.title), size: 20, at: CGPoint(x: headingX, y: top - 26))
        let headingWidth = max(1, W - insets.left - insets.right - 118)
        heading.fontSize *= min(1, headingWidth / max(heading.frame.width, 1))
        let hint: String
        switch mode {
        case .easy: hint = L("簡單或普通過關的關卡都可以選")
        case .hard: hint = L("只能選普通過關的關卡")
        }
        addLabel(hint, size: 12, at: CGPoint(x: centerX, y: top - 50), alpha: 0.5, bold: false)

        let back = ButtonNode(size: CGSize(width: 84, height: 32), title: L("‹ 主畫面"),
                              fill: colorSecondary, titleSize: 14) { [weak self] in self?.showMainMenu() }
        addButton(back, to: menuLayer, at: CGPoint(x: insets.left + 18 + 42, y: top - 26))

        let stages = LevelCatalog.stages
        let areaTop = top - 72
        let areaBottom = insets.bottom + 16
        let rowHeight = (areaTop - areaBottom) / CGFloat(stages.count)
        let buttonHeight = max(34, min(60, rowHeight - 28))
        let gap: CGFloat = 8
        let maxPerRow = stages.map { $0.pieces.count }.max() ?? 5
        let usable = W - insets.left - insets.right - 32
        let buttonWidth = min(isWideLayout ? 96 : 76, (usable - gap * CGFloat(maxPerRow - 1)) / CGFloat(maxPerRow))
        // 整個格子置中（寬螢幕不會擠在左邊）
        let gridWidth = buttonWidth * CGFloat(maxPerRow) + gap * CGFloat(maxPerRow - 1)
        let left = max(insets.left + 16, centerX - gridWidth / 2)

        for (row, stage) in stages.enumerated() {
            let rowTop = areaTop - CGFloat(row) * rowHeight
            addLabel("\(stage.gridSize) × \(stage.gridSize)", size: 14,
                     at: CGPoint(x: left, y: rowTop - 10), alpha: 0.8, align: .left)

            for (col, index) in LevelCatalog.indices(ofStage: stage.gridSize).enumerated() {
                let spec = LevelCatalog.levels[index]
                let unlocked = progress.isUnlocked(index, mode: mode)
                let fill: SKColor
                let subtitle: String
                if progress.record(for: spec, mode: mode) != nil {
                    fill = colorCleared
                    subtitle = progress.bestTimeMs(for: spec, mode: mode).map { "✓ \(Self.format(ms: $0))" } ?? "✓"
                } else if let other = progress.clearedByHarderMode(spec, for: mode) {
                    fill = colorCleared.withAlphaComponent(0.6)
                    subtitle = "\(other.title) ✓"
                } else if unlocked {
                    fill = colorOpen
                    subtitle = L("挑戰")
                } else {
                    fill = colorLocked
                    subtitle = "🔒"
                }
                let button = ButtonNode(
                    size: CGSize(width: buttonWidth, height: buttonHeight),
                    title: L("%lld 塊", spec.pieceCount), subtitle: subtitle,
                    fill: fill, titleSize: min(17, buttonHeight * 0.32), enabled: unlocked
                ) { [weak self] in
                    guard let self else { return }
                    self.playContext = .levelSelect
                    self.campaignRun = nil
                    self.startGame(at: index)
                }
                let x = left + buttonWidth / 2 + CGFloat(col) * (buttonWidth + gap)
                addButton(button, to: menuLayer, at: CGPoint(x: x, y: rowTop - 26 - buttonHeight / 2))
            }
        }
    }

    private func layoutGame() {
        guard !pieces.isEmpty else { return }
        let W = size.width, H = size.height
        let top = H - insets.top
        let usableWidth = W - insets.left - insets.right
        let centerX = insets.left + usableWidth / 2

        let topReserved = insets.top + 90      // 標題 + 右上按鈕
        let toolbarHeight: CGFloat = 38
        let toolbarY = insets.bottom + 16 + toolbarHeight / 2
        let toolbarCenterX: CGFloat
        let toolbarMaxWidth: CGFloat

        let fold = foldRect
        if let fold, fold.width >= fold.height {
            // 折疊螢幕展開（直向，摺痕橫在中間）：摺痕上方放待放區、下方放盤面，摺痕剛好在兩者之間。
            // 半折成「桌上型」時，盤面平放在桌上、板塊在立起來的上半部，往下拖就好。
            let gap: CGFloat = 14
            let bottomReserved = insets.bottom + 16 + toolbarHeight + 16
            let boardAreaTop = fold.minY - gap
            let availableHeight = max(80, boardAreaTop - bottomReserved)
            let maxSide = min(W - insets.left - insets.right - 32, availableHeight)
            cellSize = floor(maxSide / CGFloat(n))
            let side = cellSize * CGFloat(n)
            boardRect = CGRect(x: centerX - side / 2, y: bottomReserved + (availableHeight - side) / 2,
                               width: side, height: side)

            let trayBottom = fold.maxY + gap
            trayRect = CGRect(x: insets.left + 16, y: trayBottom,
                              width: W - insets.left - insets.right - 32,
                              height: max(40, H - topReserved - trayBottom))
            toolbarCenterX = centerX
            toolbarMaxWidth = usableWidth - 32
        } else if let fold {
            // 摺痕是直的（萬一系統以橫向顯示）：待放區在左、盤面在右，各自避開摺痕
            let gap: CGFloat = 14
            let leftEdge = insets.left + 24
            let rightEdge = W - insets.right - 24
            let bottom = insets.bottom + 20
            let availableHeight = H - topReserved - bottom
            let boardLeft = fold.maxX + gap
            let maxSide = min(availableHeight, rightEdge - boardLeft)
            cellSize = floor(maxSide / CGFloat(n))
            let side = cellSize * CGFloat(n)
            boardRect = CGRect(x: boardLeft + (rightEdge - boardLeft - side) / 2,
                               y: bottom + (availableHeight - side) / 2, width: side, height: side)

            let trayBottom = insets.bottom + 16 + toolbarHeight + 24
            trayRect = CGRect(x: leftEdge, y: trayBottom,
                              width: max(80, fold.minX - gap - leftEdge),
                              height: max(40, H - topReserved - trayBottom))
            toolbarCenterX = trayRect.midX
            toolbarMaxWidth = trayRect.width
        } else if isWideLayout {
            // 寬螢幕（iPad 橫向）：盤面在右邊，待放區與工具列在左邊
            let leftEdge = insets.left + 24
            let rightEdge = W - insets.right - 24
            let bottom = insets.bottom + 20
            let availableHeight = H - topReserved - bottom
            let maxSide = min(availableHeight, (rightEdge - leftEdge) * 0.55)
            cellSize = floor(maxSide / CGFloat(n))
            let side = cellSize * CGFloat(n)
            boardRect = CGRect(x: rightEdge - side, y: bottom + (availableHeight - side) / 2, width: side, height: side)

            let columnRight = boardRect.minX - 36
            let trayBottom = insets.bottom + 16 + toolbarHeight + 24
            trayRect = CGRect(x: leftEdge, y: trayBottom,
                              width: max(80, columnRight - leftEdge),
                              height: max(40, H - topReserved - trayBottom))
            toolbarCenterX = trayRect.midX
            toolbarMaxWidth = trayRect.width
        } else {
            // 直向：上面待放區、下面盤面、最下面工具列
            let bottomReserved = insets.bottom + 16 + toolbarHeight + 16
            let available = H - topReserved - bottomReserved
            let maxSide = min(usableWidth - 32, available * 0.55)
            cellSize = floor(maxSide / CGFloat(n))
            let side = cellSize * CGFloat(n)
            boardRect = CGRect(x: centerX - side / 2, y: bottomReserved, width: side, height: side)

            let trayTop = H - topReserved
            let trayBottom = boardRect.maxY + 20
            trayRect = CGRect(x: insets.left + 16, y: trayBottom, width: usableWidth - 32, height: max(40, trayTop - trayBottom))
            toolbarCenterX = centerX
            toolbarMaxWidth = usableWidth - 32
        }

        updateInfoLabel()
        // 標題放在左邊「☰ 主畫面」與右邊按鈕（「？」新手教學，還有「免廣告」時加上它）中間
        let showsRemoveAds = PremiumAccess.showsAds
        let helpSize = CGSize(width: 32, height: 28)
        let leftUsed = insets.left + 18 + 74 + 8
        let rightUsed = insets.right + 18 + helpSize.width + (showsRemoveAds ? 8 + 84 : 0) + 8
        let headingX = (leftUsed + W - rightUsed) / 2
        titleLabel.fontSize = 20
        let titleRoom = W - leftUsed - rightUsed
        titleLabel.fontSize *= min(1, max(1, titleRoom) / max(titleLabel.frame.width, 1))
        titleLabel.position = CGPoint(x: headingX, y: top - 26)
        infoLabel.position = CGPoint(x: centerX, y: top - 49)
        timerLabel.position = CGPoint(x: centerX, y: top - 70)
        banner.position = CGPoint(x: boardRect.midX, y: boardRect.midY)

        let context = playContext
        let menuTitle: String
        switch context {
        case .campaign: menuTitle = L("☰ 主畫面")
        case .levelSelect: menuTitle = L("☰ 選關")
        case .replay: menuTitle = L("☰ 紀錄")
        case .tutorial: menuTitle = L("☰ 主畫面")
        }
        let menuButton = ButtonNode(size: CGSize(width: 74, height: 28), title: menuTitle,
                                    fill: colorSecondary, titleSize: 13) { [weak self] in
            switch context {
            case .campaign: self?.showMainMenu()
            case .levelSelect: self?.showLevelSelect()
            case .replay: self?.showHistory()
            case .tutorial: self?.showMainMenu()   // 中途離開：教學還沒完成，下次開始遊戲會再出現
            }
        }
        addButton(menuButton, to: hudButtons, at: CGPoint(x: insets.left + 18 + 37, y: top - 22))
        // 右上角：「？」新手教學（最右邊），有廣告時「免廣告」在它左邊
        let help = ButtonNode(size: helpSize, title: "？", fill: colorSecondary, titleSize: 13) { [weak self] in
            self?.helpTapped()
        }
        help.accessibilityLabel = L("新手教學")
        let helpX = W - insets.right - 18 - helpSize.width / 2
        addButton(help, to: hudButtons, at: CGPoint(x: helpX, y: top - 22))
        if showsRemoveAds {
            let removeAds = makeRemoveAdsButton()
            addButton(removeAds, to: hudButtons,
                      at: CGPoint(x: helpX - helpSize.width / 2 - 8 - removeAds.buttonSize.width / 2, y: top - 22))
        }

        // 下方工具列：收回 / 提示（每關一次；闖關另外受整次遊戲的次數限制）/ 放棄
        // 不提供重整：題目不能換，排行榜才公平
        var tools: [(String, SKColor, Bool, () -> Void)] = []
        var hintToolIndex: Int?
        if awaitingStart {
            // 還沒開始：不顯示工具列，改成蓋在盤面上的「要玩這一關嗎？」卡片
            drawStartPrompt()
        } else {
            tools.append((L("↺ 收回"), colorSecondary, true, { [weak self] in self?.returnAllToTray() }))
            let hintColor = SKColor(red: 0.62, green: 0.48, blue: 0.16, alpha: 1)
            if isRankedRun {
                // 闖關：每關最多一次，用過就拿掉；免費次數用完改成看廣告拿（免廣告玩家直接拿）
                if hintCount == 0 {
                    let left = runHintsLeft
                    let title = left > 0
                        ? L("💡 提示 ×%lld", left)
                        : (rankedHintNeedsAd ? L("🎬 看廣告提示") : L("💡 提示"))
                    tools.append((title, hintColor, hasUnhintedPieces, { [weak self] in self?.hintTapped() }))
                    hintToolIndex = tools.count - 1
                }
            } else if showsTimeoutHint {
                // 超時後還沒拿到額外提示（例如廣告沒拉到）：保留入口，可以再試
                tools.append((hintCount == 0 ? L("💡 兩個提示") : L("💡 第二個提示"), hintColor, true,
                              { [weak self] in self?.timeoutHintTapped() }))
                hintToolIndex = tools.count - 1
            } else if hintCount == 0 {
                // 提示只有一次，用過就拿掉
                hintButtonShowsFree = penaltiesApply && hintIsPenaltyFree
                tools.append((hintButtonShowsFree ? L("💡 不加時提示") : L("💡 提示"), hintColor, true,
                              { [weak self] in self?.hintTapped() }))
                hintToolIndex = tools.count - 1
            }
            // 「放棄」一開始就有（教學關沒有）
            if playContext != .tutorial {
                tools.append((L("🏳 放棄"), colorHard, true, { [weak self] in self?.giveUpTapped() }))
            }
        }
        let toolGap: CGFloat = 10
        let toolWidth = min(120, (toolbarMaxWidth - toolGap * CGFloat(max(tools.count, 1) - 1)) / CGFloat(max(tools.count, 1)))
        let toolsWidth = toolWidth * CGFloat(tools.count) + toolGap * CGFloat(tools.count - 1)
        for (i, tool) in tools.enumerated() {
            let button = ButtonNode(size: CGSize(width: toolWidth, height: toolbarHeight), title: tool.0,
                                    fill: tool.1, titleSize: 14, enabled: tool.2, action: tool.3)
            let x = toolbarCenterX - toolsWidth / 2 + toolWidth / 2 + CGFloat(i) * (toolWidth + toolGap)
            addButton(button, to: hudButtons, at: CGPoint(x: x, y: toolbarY))
            if i == hintToolIndex { hintButtonPosition = button.position }   // 教學最後一步指這顆
        }

        drawBoard()
        drawHints()
        computeTraySlots()

        for piece in pieces {
            piece.rebuild(cellSize: cellSize)
            if piece === drag?.piece { continue }
            piece.removeAction(forKey: "move")
            if let origin = piece.gridOrigin {
                piece.position = center(of: piece, at: origin)
                piece.setScale(1)
            } else {
                piece.position = piece.traySlot
                piece.setScale(piece.trayScale)
            }
        }
        applyStartBlur()
        drawTutorial()
    }

    private func drawBoard() {
        boardLayer.removeAllChildren()

        let bg = SKShapeNode(rect: boardRect.insetBy(dx: -8, dy: -8), cornerRadius: 14)
        bg.fillColor = Theme.board
        bg.strokeColor = .clear
        boardLayer.addChild(bg)

        let path = CGMutablePath()
        for i in 0...n {
            let x = boardRect.minX + CGFloat(i) * cellSize
            path.move(to: CGPoint(x: x, y: boardRect.minY))
            path.addLine(to: CGPoint(x: x, y: boardRect.maxY))
            let y = boardRect.minY + CGFloat(i) * cellSize
            path.move(to: CGPoint(x: boardRect.minX, y: y))
            path.addLine(to: CGPoint(x: boardRect.maxX, y: y))
        }
        let dash = max(2, cellSize * 0.1)
        let grid = SKShapeNode(path: path.copy(dashingWithPhase: 0, lengths: [dash, dash]))
        grid.strokeColor = Theme.gridLine
        grid.lineWidth = 1
        boardLayer.addChild(grid)
    }

    /// 上方待放區：每塊一個正方形槽位（邊長 = max(寬,高)），旋轉也不會改變位置。
    /// 預排（固定）的板塊不佔待放區位置。
    private func computeTraySlots() {
        let trayPieces = pieces.filter { !$0.locked }
        guard !trayPieces.isEmpty else { return }
        var t = cellSize * 0.8
        while t > 3 {
            if let slots = packTray(trayPieces, cell: t) {
                apply(slots: slots, to: trayPieces, cell: t)
                return
            }
            t -= 0.5
        }
        let fallback = trayPieces.map { _ in CGPoint(x: trayRect.midX, y: trayRect.midY) }
        apply(slots: packTray(trayPieces, cell: 3) ?? fallback, to: trayPieces, cell: 3)
    }

    private func apply(slots: [CGPoint], to trayPieces: [PieceNode], cell t: CGFloat) {
        for (piece, slot) in zip(trayPieces, slots) {
            piece.traySlot = slot
            piece.trayScale = t / cellSize
        }
    }

    private func packTray(_ pieces: [PieceNode], cell t: CGFloat, in bounds: CGRect? = nil) -> [CGPoint]? {
        let area = bounds ?? trayRect
        let gap = max(6, t * 0.5)
        var rows: [[(index: Int, side: CGFloat)]] = [[]]
        var rowWidths: [CGFloat] = [0]
        var rowHeights: [CGFloat] = [0]

        for (i, piece) in pieces.enumerated() {
            let side = CGFloat(max(piece.cols, piece.rows)) * t
            if side > area.width { return nil }
            let last = rows.count - 1
            let needed = rows[last].isEmpty ? side : rowWidths[last] + gap + side
            if needed > area.width {
                rows.append([]); rowWidths.append(0); rowHeights.append(0)
            }
            let r = rows.count - 1
            rowWidths[r] = rows[r].isEmpty ? side : rowWidths[r] + gap + side
            rowHeights[r] = max(rowHeights[r], side)
            rows[r].append((i, side))
        }

        let totalHeight = rowHeights.reduce(0, +) + gap * CGFloat(rows.count - 1)
        if totalHeight > area.height { return nil }

        var result = Array(repeating: CGPoint.zero, count: pieces.count)
        var y = area.midY + totalHeight / 2
        for (r, row) in rows.enumerated() {
            var x = area.midX - rowWidths[r] / 2
            let centerY = y - rowHeights[r] / 2
            for item in row {
                result[item.index] = CGPoint(x: x + item.side / 2, y: centerY)
                x += item.side + gap
            }
            y -= rowHeights[r] + gap
        }
        return result
    }

    // MARK: - 盤面運算

    private func center(of piece: PieceNode, at origin: Cell) -> CGPoint {
        CGPoint(x: boardRect.minX + (CGFloat(origin.c) + CGFloat(piece.cols) / 2) * cellSize,
                y: boardRect.maxY - (CGFloat(origin.r) + CGFloat(piece.rows) / 2) * cellSize)
    }

    private func fits(_ piece: PieceNode, at origin: Cell) -> Bool {
        for cell in piece.cells {
            let c = origin.c + cell.c, r = origin.r + cell.r
            guard c >= 0, c < n, r >= 0, r < n, occupancy[r * n + c] == nil else { return false }
        }
        return true
    }

    private func setOccupancy(_ piece: PieceNode, _ value: Int?) {
        guard let o = piece.gridOrigin else { return }
        for cell in piece.cells {
            occupancy[(o.r + cell.r) * n + (o.c + cell.c)] = value
        }
    }

    /// 依板塊目前位置找最近、放得下的格子（容許約一格內的偏差，達到「吸過去」的效果）。
    private func snapTarget(for piece: PieceNode) -> Cell? {
        let fx = (piece.position.x - boardRect.minX) / cellSize - CGFloat(piece.cols) / 2
        let fy = (boardRect.maxY - piece.position.y) / cellSize - CGFloat(piece.rows) / 2
        let bc = Int(fx.rounded()), br = Int(fy.rounded())

        var candidates: [(cell: Cell, dist: CGFloat)] = []
        for dr in -1...1 {
            for dc in -1...1 {
                let cell = Cell(c: bc + dc, r: br + dr)
                let dist = hypot(fx - CGFloat(cell.c), fy - CGFloat(cell.r))
                if dist < 1.0 { candidates.append((cell, dist)) }
            }
        }
        candidates.sort { $0.dist < $1.dist }
        return candidates.first { fits(piece, at: $0.cell) }?.cell
    }

    /// playFeedback：放回原處或旋轉後重新放好時不另外出聲
    private func place(_ piece: PieceNode, at origin: Cell, playFeedback: Bool = true) {
        piece.gridOrigin = origin
        setOccupancy(piece, piece.pieceID)
        piece.run(.group([
            .move(to: center(of: piece, at: origin), duration: 0.08),
            .scale(to: 1, duration: 0.08),
        ]), withKey: "move")
        if playFeedback { feedback.place() }
        if tutorialStep == .drag { advanceTutorial() }
        saveBoard()
        checkWin()
    }

    private func returnToTray(_ piece: PieceNode) {
        setOccupancy(piece, nil)
        piece.gridOrigin = nil
        let move = SKAction.group([
            .move(to: piece.traySlot, duration: 0.18),
            .scale(to: piece.trayScale, duration: 0.18),
        ])
        move.timingMode = .easeOut
        piece.run(move, withKey: "move")
        saveBoard()
    }

    private func returnAllToTray() {
        guard drag == nil, !isTransitioning else { return }
        let placed = pieces.filter { $0.isPlaced && !$0.locked }
        guard !placed.isEmpty else { return }
        placed.forEach(returnToTray)
        feedback.drop()
    }

    /// Drag previews, tutorial targets and hints share the solid piece silhouette.
    private func boardPieceOutline(_ cells: [Cell], at origin: Cell) -> CGPath {
        PieceOutline.path(cells: cells.map { ($0.c, $0.r) }, cellSize: cellSize,
                          origin: CGPoint(x: boardRect.minX + CGFloat(origin.c) * cellSize,
                                          y: boardRect.maxY - CGFloat(origin.r) * cellSize),
                          inset: cellSize * 0.035, cornerRadius: cellSize * 0.16)
    }

    private func updatePreview(for piece: PieceNode) {
        let target = snapTarget(for: piece)
        if let target, target != lastSnapTarget { feedback.snapChanged() }
        lastSnapTarget = target
        guard let origin = target else {
            preview.isHidden = true
            return
        }
        preview.path = boardPieceOutline(piece.cells, at: origin)
        preview.fillColor = piece.color.withAlphaComponent(0.3)
        preview.isHidden = false
    }

    /// 普通模式的正規遊戲（闖關）：免費提示共用次數、用完看廣告拿，都不加時間；放棄就結束這次遊戲（CampaignRules）
    private var isRankedRun: Bool { playContext == .campaign && mode.recordsTime && campaignRun != nil }

    /// 這次闖關剩下的免費提示次數
    private var runHintsLeft: Int { campaignRun?.hintsLeft ?? 0 }

    /// 闖關：免費提示用完後，這次提示要看廣告（購買免廣告的玩家直接拿）
    private var rankedHintNeedsAd: Bool {
        runHintsLeft == 0 && GameConfigStore.current.adRequiredForHint && PremiumAccess.showsAds
    }

    /// 提示懲罰、超時只用在普通模式的選關（簡單模式不計時、不上榜；闖關改用 CampaignRules，都關掉）
    private var penaltiesApply: Bool { mode.recordsTime && playContext != .tutorial && !isRankedRun }

    /// 這次提示不加時間：已經玩超過提示懲罰時間（或成績已經固定為上限）
    private var hintIsPenaltyFree: Bool { scoreCapped || elapsed >= rules.penaltySeconds }

    /// 提示都要看廣告（購買免廣告的玩家除外）；闖關另外看 rankedHintNeedsAd
    private var hintNeedsAd: Bool {
        playContext != .tutorial && !isRankedRun
            && GameConfigStore.current.adRequiredForHint && PremiumAccess.showsAds
    }

    /// 超時後的額外提示入口：還沒提示過給兩個、提示過一次再給一個；拿到之後就消失
    private var showsTimeoutHint: Bool { scoreCapped && hintCount <= 1 && hasUnhintedPieces }

    /// 現在提示會加幾秒：補到懲罰時間為止（已經玩超過就是 0）
    private var hintPenaltyIfNow: Double { penaltiesApply ? max(0, rules.penaltySeconds - elapsed) : 0 }

    /// 還有沒提示過的板塊
    private var hasUnhintedPieces: Bool { pieces.contains { !$0.hinted && !$0.locked } }

    // MARK: - 電腦難度

    /// 目前這一局的正解（每塊佔的格子 index）
    private var currentSolutionIndices: [[Int]] {
        pieces.map { piece in
            piece.solutionCells.map { (piece.solutionOrigin.r + $0.r) * n + (piece.solutionOrigin.c + $0.c) }
        }
    }

    /// 開局時在背景算這一局的電腦難度（只有困難模式：空盤、可旋轉，跟公式校正的條件一樣）
    private func computeRoundDifficulty() {
        roundDifficulty = nil
        guard mode == .hard, !pieces.isEmpty else { return }
        let cells = currentSolutionIndices
        let gridSize = n
        let token = puzzleID
        Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                RoundDifficulty.compute(gridSize: gridSize, pieces: cells)
            }.value
            guard let self, self.puzzleID == token else { return }
            self.roundDifficulty = RoundDifficulty(points: result.points, units: result.units,
                                                   gridSize: gridSize, pieceCount: cells.count)
            if self.awaitingStart, case .playing = self.phase { self.layout() }   // 更新開局卡片
        }
    }

    /// 背景還沒算好就過關時，直接算
    private func currentRoundDifficultyNow() -> RoundDifficulty {
        let cells = currentSolutionIndices
        let result = RoundDifficulty.compute(gridSize: n, pieces: cells)
        return RoundDifficulty(points: result.points, units: result.units, gridSize: n, pieceCount: cells.count)
    }

    // MARK: - 開始前：要不要玩這一關

    /// 開始前的關卡卡片（跟動物消消、動物轉轉的關卡任務一樣）：
    /// 整個畫面蓋上半透明深色遮罩（不模糊），中間一張大卡片：關卡名稱、這關所有要放的板塊。
    /// 沒有按鈕：2 秒後自動開始，或點一下畫面提早開始（跟其他兩款一樣）。左上「主畫面」、右上「？」維持可以按。
    /// 不提供重整板塊：題目不能換，排行榜才公平。
    private func drawStartPrompt() {
        let W = size.width, H = size.height
        // 上方按鈕列（主畫面、？、免廣告）放在遮罩上面，還是可以按
        for node in hudButtons.children { node.zPosition = 50 }

        let dim = SKShapeNode(rect: CGRect(x: -20, y: -20, width: W + 40, height: H + 40))
        dim.fillColor = SKColor(white: 0, alpha: 0.45)
        dim.strokeColor = .clear
        dim.zPosition = 1
        hudButtons.addChild(dim)

        // 卡片可以用的範圍：上方按鈕列以下、底部安全區以上
        let areaTop = H - insets.top - 56
        let areaBottom = insets.bottom + 16
        let cardWidth = min(W - insets.left - insets.right - 32, 440)
        let innerWidth = cardWidth - 40
        // 卡片固定的部分（板塊以外）：上留白 22、小標、大標、說明、下留白 22，跟下面排版的位置對應
        let fixedHeight: CGFloat = 150
        let maxPiecesHeight = max(60, areaTop - areaBottom - fixedHeight)

        // 這關所有要放的板塊（預排固定的不算），編號順序排；找最大的格子尺寸讓全部塞得進去
        let movable = pieces.filter { !$0.locked }.sorted { $0.pieceID < $1.pieceID }
        let gap: CGFloat = 12
        func pack(_ cell: CGFloat) -> (rows: [[(PieceNode, CGSize)]], height: CGFloat) {
            var rows: [[(PieceNode, CGSize)]] = [[]]
            var rowWidth: CGFloat = 0
            for piece in movable {
                let box = CGSize(width: CGFloat(piece.cols) * cell, height: CGFloat(piece.rows) * cell)
                if !rows[rows.count - 1].isEmpty, rowWidth + gap + box.width > innerWidth {
                    rows.append([])
                    rowWidth = 0
                }
                rowWidth += (rows[rows.count - 1].isEmpty ? 0 : gap) + box.width
                rows[rows.count - 1].append((piece, box))
            }
            var height = gap * CGFloat(max(rows.count - 1, 0))
            for row in rows { height += row.map { item in item.1.height }.max() ?? 0 }
            return (rows, height)
        }
        var miniCell: CGFloat = 30
        var packed = pack(miniCell)
        while miniCell > 8, packed.height > maxPiecesHeight
                || packed.rows.contains(where: { $0.count == 1 && $0[0].1.width > innerWidth }) {
            miniCell -= 1
            packed = pack(miniCell)
        }

        let cardHeight = fixedHeight + packed.height
        let center = CGPoint(x: insets.left + (W - insets.left - insets.right) / 2,
                             y: max(areaBottom + cardHeight / 2, (areaTop + areaBottom) / 2))
        let card = SKShapeNode(rectOf: CGSize(width: cardWidth, height: cardHeight), cornerRadius: 20)
        card.fillColor = BrandArtwork.surface
        card.strokeColor = .clear
        card.position = center
        card.zPosition = 2
        hudButtons.addChild(card)

        func label(_ text: String, font: String, size: CGFloat, color: SKColor, y: CGFloat) {
            let l = SKLabelNode(fontNamed: font)
            l.text = text
            l.fontSize = size
            l.fontColor = color
            l.verticalAlignmentMode = .center
            l.position = CGPoint(x: center.x, y: y)
            l.zPosition = 3
            hudButtons.addChild(l)
        }

        // 小標：難度 · 盤面大小 · 塊數；大標：LEVEL N（正規遊戲、選關），重玩顯示 REPLAY
        var y = center.y + cardHeight / 2 - 22 - 8
        label("\(mode.title) · \(level.title)", font: AppFont.regular, size: 13, color: BrandArtwork.muted, y: y)
        y -= 8 + 8 + 15
        let heading: String
        switch playContext {
        case .campaign, .levelSelect: heading = "LEVEL \(levelIndex + 1)"
        case .replay: heading = "REPLAY"
        case .tutorial: heading = L("新手教學")
        }
        label(heading, font: AppFont.semibold, size: 28, color: Theme.text, y: y)
        y -= 15 + 8 + 8

        // 板塊（跟盤面上一樣的顏色與動物），一排一排置中
        var rowTop = y - 8
        for row in packed.rows {
            let rowHeight = row.map { $0.1.height }.max() ?? 0
            let rowWidth = row.map { item in item.1.width }.reduce(0, +) + gap * CGFloat(max(row.count - 1, 0))
            var x = center.x - rowWidth / 2
            for (piece, box) in row {
                let mini = PieceNode(id: piece.pieceID, state: piece.savedState)
                mini.rebuild(cellSize: miniCell)
                mini.position = CGPoint(x: x + box.width / 2, y: rowTop - rowHeight / 2)
                mini.zPosition = 3
                hudButtons.addChild(mini)
                x += box.width + gap
            }
            rowTop -= rowHeight + gap
        }
        y -= 8 + packed.height + 20

        // 說明：困難模式顯示電腦判定的難度（算好才顯示），其他顯示何時開始計時
        var note: String
        if mode == .hard, let difficulty = roundDifficulty {
            note = L("電腦難度 %@ · %lld 點", PuzzleDifficulty.starText(difficulty.stars), Int(difficulty.points.rounded()))
        } else {
            note = L("卡片消失後才開始計時")
        }
        if isRankedRun {
            // 闖關：剩下的免費提示
            note += " · " + L("💡 免費提示剩 %lld 次", runHintsLeft)
        }
        // 沒有按鈕、也不顯示提示文字：2 秒後自動開始（startLevel 排好），或點畫面任何地方提早開始
        label(note, font: AppFont.regular, size: 13, color: BrandArtwork.muted, y: y)
    }

    /// 開始前的板塊不再模糊（開局卡片上已經全部列出來），全部放在 pieceLayer
    private func applyStartBlur() {
        for piece in pieces where piece.parent !== pieceLayer {
            piece.move(toParent: pieceLayer)
        }
    }

    /// 開局卡片 2 秒後自動開始（同一關重排版面不會重新計算）
    private func scheduleAutoStart() {
        removeAction(forKey: "autoStart")
        guard awaitingStart else { return }
        let token = puzzleID
        run(.sequence([
            .wait(forDuration: 2),
            .run { [weak self] in
                guard let self, self.puzzleID == token else { return }
                self.startPuzzleTapped()
            },
        ]), withKey: "autoStart")
    }

    /// 開始拼圖（2 秒到或點一下）：開始計時、可以拖曳；第一次玩的話接著顯示教學
    private func startPuzzleTapped() {
        guard case .playing = phase, awaitingStart, !isTransitioning else { return }
        removeAction(forKey: "autoStart")
        awaitingStart = false
        timerRunning = true
        lastUpdateTime = nil
        saveBoard()
        layout()
    }

    // MARK: - 新手教學

    /// 新手教學關（5×5 3 塊）：一開始就帶教學，不計時、不存盤面、不記錄、不排名
    private func startTutorialLevel() {
        clearGame()
        leaveReplay()
        campaignRun = nil
        playContext = .tutorial
        phase = .playing
        startLevel(0, startImmediately: true)
    }

    /// 教學關拼完：記成看過教學，接著進正規遊戲（從 5×5 4 塊開始）
    private func finishTutorialLevel() {
        TutorialProgress.isDone = true
        timerRunning = false
        banner.text = L("🎉 教學完成！")
        celebrate(.cleared)
        runAfterCelebration { [weak self] in
            guard let self else { return }
            guard let presenter = self.topViewController() else {
                self.clearGame()
                self.continueCampaign()
                return
            }
            self.isModalActive = true
            let alert = UIAlertController(
                title: L("🎉 教學完成！"),
                message: L("你已經會玩了！\n接下來從 5×5 第 1 關開始正規遊戲，每關的開局卡片消失後才開始計時，成績會列入排行榜。"),
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: L("開始遊戲"), style: .default) { [weak self] _ in
                self?.endModal()
                self?.clearGame()
                self?.continueCampaign()
            })
            alert.addAction(UIAlertAction(title: L("回主畫面"), style: .cancel) { [weak self] _ in
                self?.endModal()
                self?.showMainMenu()
            })
            presenter.present(alert, animated: true)
        }
    }

    /// 教學中按「略過」：記成看過，直接進正規遊戲
    private func skipTutorialLevel() {
        guard playContext == .tutorial else {
            finishTutorial()
            return
        }
        TutorialProgress.isDone = true
        clearGame()          // 教學關不存盤面，先清掉再切到正規遊戲
        continueCampaign()
    }

    private func advanceTutorial() {
        switch tutorialStep {
        case .drag: tutorialStep = mode.allowsRotation ? .rotate : .finish
        case .rotate: tutorialStep = .finish
        default: break
        }
        drawTutorial()
    }

    /// 收起教學說明（教學關裡按「知道了」後繼續拼完）
    private func finishTutorial() {
        tutorialStep = nil
        clearTutorialNodes()
        lastUpdateTime = nil
    }

    private func clearTutorialNodes() {
        let tutorialButtons = tutorialLayer.children.compactMap { $0 as? ButtonNode }
        activeButtons.removeAll { button in tutorialButtons.contains { $0 === button } }
        tutorialLayer.removeAllChildren()
    }

    /// 找一個放得下的位置（示範拖曳用）：優先用正解位置
    private func demoTarget(for piece: PieceNode) -> Cell? {
        if Set(piece.cells) == Set(piece.solutionCells), fits(piece, at: piece.solutionOrigin) {
            return piece.solutionOrigin
        }
        for r in 0..<n {
            for c in 0..<n where fits(piece, at: Cell(c: c, r: r)) {
                return Cell(c: c, r: r)
            }
        }
        return nil
    }

    private func drawTutorial() {
        clearTutorialNodes()
        guard let step = tutorialStep, case .playing = phase, !pieces.isEmpty, cellSize > 0 else { return }
        let W = size.width, top = size.height - insets.top

        // 說明框（蓋在上方標題區，右邊留給「選單」按鈕）
        let boxWidth = max(160, W - insets.left - insets.right - 32 - 90)
        let boxHeight: CGFloat = 74
        let boxCenter = CGPoint(x: insets.left + 16 + boxWidth / 2, y: top - 8 - boxHeight / 2)
        let box = SKShapeNode(rectOf: CGSize(width: boxWidth, height: boxHeight), cornerRadius: 12)
        box.fillColor = Theme.panel
        box.strokeColor = Theme.highlight.withAlphaComponent(0.7)
        box.lineWidth = 1.5
        box.position = boxCenter
        tutorialLayer.addChild(box)

        let text: String
        let stepText: String
        let totalSteps = mode.allowsRotation ? 3 : 2
        switch step {
        case .drag:
            stepText = "1/\(totalSteps)"
            text = L("按住上方的板塊，拖到下面的盤面上，靠近空位就會自動吸上去")
        case .rotate:
            stepText = "2/3"
            text = L("點一下板塊，可以順時針轉 90°，轉到合適的方向再放上去")
        case .finish:
            stepText = "\(totalSteps)/\(totalSteps)"
            text = L("把盤面全部填滿就過關！放錯可以拖回上方，卡住時可以用下方的 💡 提示")
                + (mode.allowsRotation ? "" : L("（簡單模式板塊不能旋轉）"))
        }
        let label = SKLabelNode(fontNamed: AppFont.regular)
        label.text = text
        label.fontSize = 14
        label.fontColor = Theme.text
        label.numberOfLines = 0
        label.preferredMaxLayoutWidth = boxWidth - 24
        label.horizontalAlignmentMode = .left
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: boxCenter.x - boxWidth / 2 + 12, y: boxCenter.y + 9)
        tutorialLayer.addChild(label)

        let stepLabel = SKLabelNode(fontNamed: AppFont.semibold)
        stepLabel.text = L("教學 %@", stepText)
        stepLabel.fontSize = 11
        stepLabel.fontColor = Theme.highlight.withAlphaComponent(0.9)
        stepLabel.horizontalAlignmentMode = .left
        stepLabel.verticalAlignmentMode = .center
        stepLabel.position = CGPoint(x: boxCenter.x - boxWidth / 2 + 12, y: boxCenter.y - boxHeight / 2 + 14)
        tutorialLayer.addChild(stepLabel)

        let isLast = step == .finish
        let button = ButtonNode(size: CGSize(width: isLast ? 72 : 56, height: 24), title: isLast ? L("知道了") : L("略過"),
                                fill: isLast ? colorEasy : colorSecondary, titleSize: 12) { [weak self] in
            if isLast { self?.finishTutorial() } else { self?.skipTutorialLevel() }
        }
        button.position = CGPoint(x: boxCenter.x + boxWidth / 2 - (isLast ? 44 : 36), y: boxCenter.y - boxHeight / 2 + 16)
        tutorialLayer.addChild(button)
        activeButtons.append(button)

        // 手指動畫
        let hand = SKLabelNode(text: "👆")
        hand.fontSize = 40
        hand.verticalAlignmentMode = .top        // 指尖在節點位置
        hand.horizontalAlignmentMode = .center
        hand.alpha = 0

        let movable = pieces.filter { !$0.locked && !$0.isPlaced && $0 !== drag?.piece }
        switch step {
        case .drag:
            guard let piece = movable.first(where: { demoTarget(for: $0) != nil }),
                  let origin = demoTarget(for: piece) else { return }
            // 目標位置的虛線框
            let path = boardPieceOutline(piece.cells, at: origin)
            let ghost = SKShapeNode(path: path.copy(dashingWithPhase: 0, lengths: [6, 4]))
            ghost.strokeColor = Theme.ghost
            ghost.lineWidth = 2
            ghost.zPosition = -1
            ghost.run(.repeatForever(.sequence([.fadeAlpha(to: 0.3, duration: 0.6), .fadeAlpha(to: 1, duration: 0.6)])))
            tutorialLayer.addChild(ghost)

            let start = piece.traySlot
            let end = center(of: piece, at: origin)
            let move = SKAction.move(to: end, duration: 1.0)
            move.timingMode = .easeInEaseOut
            hand.position = start
            hand.run(.repeatForever(.sequence([
                .move(to: start, duration: 0),
                .fadeIn(withDuration: 0.2),
                .scale(to: 0.85, duration: 0.15),   // 按住
                move,
                .scale(to: 1, duration: 0.15),      // 放開
                .fadeOut(withDuration: 0.3),
                .wait(forDuration: 0.5),
            ])))
            tutorialLayer.addChild(hand)

        case .rotate:
            guard let piece = movable.first(where: { Set($0.cells) != Set($0.solutionCells) }) ?? movable.first else { return }
            hand.position = CGPoint(x: piece.traySlot.x, y: piece.traySlot.y)
            hand.run(.repeatForever(.sequence([
                .fadeIn(withDuration: 0.2),
                .scale(to: 0.8, duration: 0.12),
                .scale(to: 1, duration: 0.12),
                .wait(forDuration: 0.3),
                .scale(to: 0.8, duration: 0.12),
                .scale(to: 1, duration: 0.12),
                .fadeOut(withDuration: 0.3),
                .wait(forDuration: 0.4),
            ])))
            tutorialLayer.addChild(hand)

            let arrow = SKLabelNode(fontNamed: AppFont.semibold)
            arrow.text = "↻"
            arrow.fontSize = 30
            arrow.fontColor = Theme.highlight
            arrow.verticalAlignmentMode = .center
            arrow.position = CGPoint(x: piece.traySlot.x + cellSize * 0.9, y: piece.traySlot.y + cellSize * 0.6)
            arrow.run(.repeatForever(.sequence([
                .rotate(byAngle: -.pi * 2, duration: 1.2),
            ])))
            tutorialLayer.addChild(arrow)

        case .finish:
            guard let target = hintButtonPosition else { return }
            let pointer = SKLabelNode(text: "👇")
            pointer.fontSize = 34
            pointer.verticalAlignmentMode = .bottom
            pointer.position = CGPoint(x: target.x, y: target.y + 22)
            pointer.run(.repeatForever(.sequence([
                .moveBy(x: 0, y: 8, duration: 0.4),
                .moveBy(x: 0, y: -8, duration: 0.4),
            ])))
            tutorialLayer.addChild(pointer)
        }
    }

    // MARK: - 我的紀錄（最近 10 局，只存在手機裡）

    private func showHistory() {
        clearGame()
        leaveReplay()
        phase = .history
        historyEntries = PlayHistory.entries
        layout()
    }

    /// 例：12/07 11:20
    private static func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.setLocalizedDateFormatFromTemplate("MMdd HH:mm")
        return formatter.string(from: date)
    }

    private func buildHistoryList() {
        let W = size.width, H = size.height
        let safeWidth = W - insets.left - insets.right
        let centerX = insets.left + safeWidth / 2
        let top = H - insets.top
        let width = min(safeWidth - 36, 540)
        let headingX = max(centerX, (insets.left + 18 + 84 + 12 + W - insets.right - 16) / 2)
        addLabel(L("我的紀錄"), size: 20, at: CGPoint(x: headingX, y: top - 26))
        let back = ButtonNode(size: CGSize(width: 84, height: 32), title: L("‹ 主畫面"),
                              fill: colorSecondary, titleSize: 14) { [weak self] in self?.showMainMenu() }
        addButton(back, to: menuLayer, at: CGPoint(x: insets.left + 18 + 42, y: top - 26))
        addLabel(L("最近 %lld 局，只存在這支手機。點一下可以再玩一次", PlayHistory.limit), size: 12,
                 at: CGPoint(x: centerX, y: top - 58), alpha: 0.55, bold: false)
        addLabel(L("重玩不會更新線上成績"), size: 12,
                 at: CGPoint(x: centerX, y: top - 76), alpha: 0.55, bold: false)

        let areaTop = top - 96
        let areaBottom = insets.bottom + 16
        guard !historyEntries.isEmpty else {
            let label = SKLabelNode(fontNamed: AppFont.regular)
            label.text = L("還沒有紀錄，先去玩一局吧！")
            label.fontSize = 16
            label.fontColor = Theme.muted
            label.numberOfLines = 0
            label.preferredMaxLayoutWidth = width - 24
            label.verticalAlignmentMode = .center
            label.position = CGPoint(x: centerX, y: (areaTop + areaBottom) / 2)
            menuLayer.addChild(label)
            return
        }

        let gap: CGFloat = 8
        let slots = CGFloat(PlayHistory.limit)
        let rowHeight = min(64, max(40, (areaTop - areaBottom - gap * (slots - 1)) / slots))
        for (i, entry) in historyEntries.enumerated() {
            let y = areaTop - rowHeight / 2 - CGFloat(i) * (rowHeight + gap)
            guard y - rowHeight / 2 >= areaBottom - 1 else { break }
            let title = L("%@ · %@", entry.level.title, entry.mode.title)
            var subtitle = Self.dateText(entry.playedAt) + " · "
            subtitle += entry.outcome == .cleared
                ? Self.format(ms: entry.scoreMs)
                : L("%@ %@", entry.outcome.title, Self.format(ms: entry.scoreMs))
            if entry.hints > 0 { subtitle += L(" · 提示 %lld 次", entry.hints) }
            if entry.fromCampaign { subtitle += L(" · 正規遊戲") }
            if boards.board(forKey: entry.boardKey)?.started == true { subtitle += L(" · 重玩中") }
            let button = ButtonNode(size: CGSize(width: width, height: rowHeight), title: title, subtitle: subtitle,
                                    fill: Theme.surface, titleSize: min(16, rowHeight * 0.3),
                                    borderColor: Theme.subtleBorder) { [weak self] in
                self?.confirmReplay(entry)
            }
            addButton(button, to: menuLayer, at: CGPoint(x: centerX, y: y))
        }
    }

    private func confirmReplay(_ entry: HistoryEntry) {
        guard let presenter = topViewController() else {
            startReplay(entry)
            return
        }
        isModalActive = true
        let resuming = boards.board(forKey: entry.boardKey)?.started == true
        let message = L("%@ · %@ · 當時成績 %@", entry.level.title, entry.mode.title, Self.format(ms: entry.scoreMs))
            + "\n" + L("重玩不會更新線上成績，也不會記進我的紀錄。")
        let alert = UIAlertController(title: resuming ? L("繼續重玩？") : L("再玩一次？"),
                                      message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("取消"), style: .cancel) { [weak self] _ in self?.endModal() })
        alert.addAction(UIAlertAction(title: resuming ? L("繼續") : L("再玩一次"), style: .default) { [weak self] _ in
            self?.endModal()
            self?.startReplay(entry)
        })
        presenter.present(alert, animated: true)
    }

    /// 重玩一局：用當時的題目與難度，結束後不記錄任何成績
    private func startReplay(_ entry: HistoryEntry) {
        clearGame()
        if modeBeforeReplay == nil { modeBeforeReplay = mode }
        mode = entry.mode
        replayEntry = entry
        campaignRun = nil
        playContext = .replay
        phase = .playing
        startLevel(levelIndex, startImmediately: true)
    }

    // MARK: - 提示 / 放棄

    private func drawHints() {
        hintLayer.removeAllChildren()
        guard cellSize > 0 else { return }
        for piece in pieces where piece.hinted {
            let path = boardPieceOutline(piece.solutionCells, at: piece.solutionOrigin)
            let node = SKShapeNode(path: path)
            node.fillColor = piece.color.withAlphaComponent(0.32)
            node.strokeColor = piece.color.withAlphaComponent(0.75)
            node.lineWidth = 1.5
            hintLayer.addChild(node)
        }
    }

    /// 工具列的提示按鈕：每關只有一次，用過就拿掉
    private func hintTapped() {
        guard case .playing = phase, drag == nil, !isTransitioning, !awaitingStart,
              hintCount == 0, hasUnhintedPieces else { return }
        if isRankedRun {
            askRankedHint(title: L("提示"), cancelTitle: nil)
            return
        }
        let needsAd = hintNeedsAd
        // 每按 3~5 次提示，改問要看廣告還是購買免廣告
        if needsAd && HintUpsell.registerPress() {
            showHintUpsell()
            return
        }
        let rules = self.rules
        let free = penaltiesApply && hintIsPenaltyFree
        var message = needsAd
            ? L("觀看廣告後，會用半透明色塊標出至少 %lld 塊板塊的正確位置。", rules.minHintPieces)
            : L("會用半透明色塊標出至少 %lld 塊板塊的正確位置。", rules.minHintPieces)
        if penaltiesApply {
            message += "\n" + (free
                ? L("你已經玩超過 %@，這次提示不加時間。", rules.penaltyText)
                : L("現在提示，成績會加 %@（把時間補到 %@ 為止；玩超過 %@ 再提示就不加）。",
                    Self.formatSeconds(hintPenaltyIfNow), rules.penaltyText, rules.penaltyText))
        }
        message += "\n" + L("每關只能提示一次。")
        let currentPuzzle = puzzleID
        confirmWithAd(title: free ? L("提示（不加時間）") : L("提示"), message: message,
                      confirmTitle: needsAd ? L("看廣告取得提示") : L("取得提示"),
                      requiresAd: needsAd) { [weak self] in
            guard let self, case .playing = self.phase, self.puzzleID == currentPuzzle,
                  !self.isTransitioning, self.hintCount == 0 else { return }
            self.applyHint(batches: 1)
        }
    }

    /// 闖關的提示：先用免費次數；用完後看廣告拿（免廣告玩家直接拿）。都不加時間、每關最多一次，
    /// 都算進這次遊戲的提示總數（全破排行先比提示總數）
    private func askRankedHint(title: String, cancelTitle: String?, intro: String? = nil) {
        guard let run = campaignRun else { return }
        let left = run.hintsLeft
        let needsAd = rankedHintNeedsAd
        var message = intro.map { $0 + "\n" } ?? ""
        if left > 0 {
            message += L("會用半透明色塊標出至少 %lld 塊板塊的正確位置，不加時間。", rules.minHintPieces) + "\n"
                + L("還有 %lld 次免費提示，每關只能用一次；進到更大的方格會再多 1 次。", left)
        } else {
            message += (needsAd
                ? L("免費提示用完了。看一段廣告，就會標出至少 %lld 塊板塊的正確位置，不加時間。", rules.minHintPieces)
                : L("免費提示用完了。仍然可以拿提示，會標出至少 %lld 塊板塊的正確位置，不加時間。", rules.minHintPieces))
                + "\n" + L("每關只能用一次。")
        }
        message += "\n" + L("全部通關的排行會先比提示次數（這次已用 %lld 次）。", run.hintsUsed)
        let confirmTitle = left > 0 ? L("用 1 次提示") : (needsAd ? L("看廣告取得提示") : L("取得提示"))
        let currentPuzzle = puzzleID
        confirmWithAd(title: title, message: message, confirmTitle: confirmTitle, cancelTitle: cancelTitle,
                      requiresAd: left == 0 && needsAd,
                      onCancel: { [weak self] in self?.layout() }) { [weak self] in
            guard let self, case .playing = self.phase, self.puzzleID == currentPuzzle,
                  !self.isTransitioning, self.isRankedRun, self.hintCount == 0, self.hasUnhintedPieces else { return }
            self.applyHint(batches: 1)
        }
    }

    /// 闖關：每玩 10 分鐘（這關還沒用過提示）問一次要不要提示
    private func showRankedHintReminder() {
        let minutes = Int(elapsed / 60)
        askRankedHint(title: L("需要提示嗎？"), cancelTitle: L("不用，繼續玩"),
                      intro: L("這一關已經玩了 %lld 分鐘。", minutes))
    }

    /// 玩超過提示懲罰時間：主動問要不要提示（這時提示不加時間，只問一次；一樣要看廣告）
    private func showHintOffer() {
        hintOffered = true
        saveBoard()
        guard hasUnhintedPieces else {
            layout()
            return
        }
        let rules = self.rules
        let needsAd = hintNeedsAd
        let message = L("已經玩了 %@，現在提示不會加時間。要標出部分板塊的位置嗎？", rules.penaltyText)
            + (needsAd ? "\n" + L("（需要先看一則廣告）") : "")
        let currentPuzzle = puzzleID
        confirmWithAd(title: L("需要提示嗎？"), message: message,
                      confirmTitle: needsAd ? L("看廣告取得提示") : L("提示我"),
                      cancelTitle: L("不用，繼續玩"),
                      requiresAd: needsAd,
                      onCancel: { [weak self] in self?.layout() }) { [weak self] in
            guard let self, case .playing = self.phase, self.puzzleID == currentPuzzle,
                  !self.isTransitioning, self.hintCount == 0 else { return }
            self.applyHint(batches: 1)
        }
    }

    /// 超過「10 分鐘 + 提示懲罰」：三個選擇，成績都以上限計算
    private func showTimeoutAlert() {
        scoreCapped = true
        saveBoard()
        updateInfoLabel()
        guard let presenter = topViewController() else {
            layout()
            return
        }
        isModalActive = true
        let rules = self.rules
        let message = L("已經超過 %@ + 提示懲罰 %@，這局成績以 %@ 計算（三個選擇都一樣）。",
                        rules.giveUpText, rules.penaltyText, Self.format(ms: rules.limitMs))
        let alert = UIAlertController(title: L("時間到了"), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("繼續玩完"), style: .default) { [weak self] _ in
            self?.endModal()
            self?.layout()
        })
        if hasUnhintedPieces {
            // 還沒用過提示：一次給兩個提示
            let needsAd = hintNeedsAd
            let title = hintCount == 0
                ? (needsAd ? L("看廣告拿兩個提示，繼續玩完") : L("給兩個提示，繼續玩完"))
                : (needsAd ? L("看廣告拿第二個提示，繼續玩完") : L("給第二個提示，繼續玩完"))
            let currentPuzzle = puzzleID
            alert.addAction(UIAlertAction(title: title, style: .default) { [weak self, weak alert] _ in
                guard let self else { return }
                let give = { [weak self] in
                    guard let self, case .playing = self.phase, self.puzzleID == currentPuzzle,
                          !self.isTransitioning else { return }
                    self.applyHint(batches: self.hintCount == 0 ? 2 : 1)
                }
                if needsAd {
                    // 先等 alert 關掉再播廣告；沒看完就照樣繼續玩
                    alert?.dismiss(animated: true) { self.showRewardedAd(then: give) }
                } else {
                    self.endModal()
                    give()
                }
            })
        }
        let hasNext = playContext == .campaign && levelIndex + 1 < LevelCatalog.levels.count
        alert.addAction(UIAlertAction(title: hasNext ? L("看結果，玩下一關") : L("看結果"), style: .default) { [weak self] _ in
            self?.endModal()
            self?.revealSolution(outcome: .revealed)
        })
        presenter.present(alert, animated: true)
    }

    /// 超時後的額外提示（工具列入口）：超時視窗選了提示但廣告沒拉到，可以從這裡再試
    private func timeoutHintTapped() {
        guard case .playing = phase, drag == nil, !isTransitioning, showsTimeoutHint else { return }
        let batches = hintCount == 0 ? 2 : 1
        let needsAd = hintNeedsAd
        let message = L("時間已經到了，這局成績固定為 %@。", Self.format(ms: rules.limitMs)) + "\n"
            + (batches == 2 ? L("再給你兩個提示，陪你把這局拼完。") : L("再給你一個提示，陪你把這局拼完。"))
        let currentPuzzle = puzzleID
        confirmWithAd(title: L("提示"), message: message,
                      confirmTitle: needsAd ? L("看廣告取得提示") : L("取得提示"),
                      requiresAd: needsAd) { [weak self] in
            guard let self, case .playing = self.phase, self.puzzleID == currentPuzzle,
                  !self.isTransitioning, self.showsTimeoutHint else { return }
            self.applyHint(batches: self.hintCount == 0 ? 2 : 1)
        }
    }

    /// 「放棄」（隨時都可以按）：顯示答案；普通模式成績以 10 分鐘 + 提示懲罰計算
    private func giveUpTapped() {
        guard case .playing = phase, drag == nil, !isTransitioning, !awaitingStart else { return }
        let rules = self.rules
        let cleared = campaignRun?.completedLevels ?? 0
        let message: String
        if isRankedRun {
            let result: String = cleared > 0
                ? L("這次的成績：過到第 %lld 關。", cleared)
                : L("這次還沒有過關，不會列入排行榜。")
            message = L("放棄會直接結束這次遊戲，不會進行下一關。") + "\n" + result
        } else if penaltiesApply {
            message = L("會直接顯示答案，這局成績以 %@ + 提示懲罰 %@ = %@ 計算。",
                        rules.giveUpText, rules.penaltyText, Self.format(ms: rules.limitMs))
        } else {
            message = L("會直接顯示答案。")
        }
        guard let presenter = topViewController() else {
            revealSolution(outcome: .gaveUp)
            return
        }
        isModalActive = true
        let currentPuzzle = puzzleID
        let alert = UIAlertController(title: isRankedRun ? L("放棄並結束遊戲？") : L("放棄這一局？"),
                                      message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("取消"), style: .cancel) { [weak self] _ in self?.endModal() })
        alert.addAction(UIAlertAction(title: L("放棄"), style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.endModal()
            guard case .playing = self.phase, self.puzzleID == currentPuzzle, !self.isTransitioning else { return }
            self.revealSolution(outcome: .gaveUp)
        })
        presenter.present(alert, animated: true)
    }

    /// 標出提示：每一批至少 minHintPieces 塊（5、6 是 2 塊，7、8 是 3 塊，9、10 是 4 塊），
    /// 格子數佔盤面 1/3 ~ 1/2，優先挑還沒放對的。
    /// 第一次提示時決定要不要加時間：玩超過懲罰時間才提示的不加。
    private func applyHint(batches: Int) {
        if hintCount == 0 {
            // 補到懲罰時間為止：越接近懲罰時間提示，加得越少；超過就不加
            hintPenaltyApplied = scoreCapped ? 0 : hintPenaltyIfNow
            hintPenaltyWaived = hintPenaltyApplied == 0
        }
        let rules = self.rules
        for _ in 0..<max(1, batches) {
            let available = pieces.filter { !$0.hinted && !$0.locked }
            guard !available.isEmpty else { break }
            let picked = HintPicker.pick(sizes: available.map { $0.solutionCells.count },
                                         preferred: available.map { !$0.isAtSolution },
                                         total: n * n, minPieces: rules.minHintPieces)
            picked.forEach { available[$0].hinted = true }
        }
        hintCount += max(1, batches)
        hintOffered = true
        if isRankedRun, var run = campaignRun {
            // 闖關：有免費次數先扣免費的（沒有就是看廣告拿的）；不管哪種都算進提示總數。先存好，中途離開也不會少算
            if run.hintsLeft > 0 { run.hintsLeft -= 1 }
            run.hintsUsed += 1
            campaignRun = run
            CampaignStore.save(run)
        }
        feedback.hint()
        layout()   // 提示按鈕改成「放棄」，也會重畫提示

        updateInfoLabel()
        hintLayer.alpha = 0
        hintLayer.run(.sequence([
            .fadeIn(withDuration: 0.2),
            .fadeAlpha(to: 0.3, duration: 0.25),
            .fadeAlpha(to: 1, duration: 0.25),
        ]))
        saveBoard()
    }

    // MARK: - 免廣告（內購）

    /// 主畫面、遊戲畫面右上角的「免廣告」按鈕
    private func makeRemoveAdsButton() -> ButtonNode {
        ButtonNode(size: CGSize(width: 84, height: 30), title: L("✨ 免廣告"),
                   fill: BrandArtwork.mint, titleSize: 13, titleColor: BrandArtwork.background,
                   borderColor: .clear) { [weak self] in self?.showRemoveAdsPrompt() }
    }

    private var purchaseActionTitle: String {
        PremiumStore.shared.displayPrice.map { L("✨ 購買免廣告（%@）", $0) } ?? L("✨ 購買免廣告")
    }

    /// 右上角按鈕：介紹免廣告、購買、恢復購買
    private func showRemoveAdsPrompt() {
        guard PremiumAccess.showsAds, let presenter = topViewController() else { return }
        let store = PremiumStore.shared
        if store.product == nil { Task { await store.loadProduct() } }
        isModalActive = true
        let alert = UIAlertController(
            title: L("拼圖，不被打擾"),
            message: L("一次購買，永久有效：\n・畫面下方不再有橫幅廣告\n・提示直接拿，不用再看廣告\n・過關後不再跳出廣告\n\n所有關卡本來就免費，購買不影響排行榜。"),
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: purchaseActionTitle, style: .default) { [weak self] _ in
            self?.purchaseRemoveAds(then: nil)
        })
        alert.addAction(UIAlertAction(title: L("恢復購買"), style: .default) { [weak self] _ in
            self?.restoreRemoveAds()
        })
        alert.addAction(UIAlertAction(title: L("以後再說"), style: .cancel) { [weak self] _ in self?.endModal() })
        presenter.present(alert, animated: true)
    }

    /// 每按 3~5 次提示跳一次：看廣告拿提示，或購買免廣告（買了直接給提示）
    private func showHintUpsell() {
        guard let presenter = topViewController() else { return }
        let store = PremiumStore.shared
        if store.product == nil { Task { await store.loadProduct() } }
        isModalActive = true
        let rules = self.rules
        var message = L("看一段短短的廣告，就能標出至少 %lld 塊板塊的位置。\n\n或是一次購買「免廣告」：之後提示直接拿，橫幅和過關廣告也通通消失。",
                        rules.minHintPieces)
        if penaltiesApply && !hintIsPenaltyFree {
            message += "\n\n" + L("提示會在成績加上 %@。", Self.formatSeconds(hintPenaltyIfNow))
        }
        let currentPuzzle = puzzleID
        let give = { [weak self] in
            guard let self, case .playing = self.phase, self.puzzleID == currentPuzzle,
                  !self.isTransitioning, self.hintCount == 0 else { return }
            self.applyHint(batches: 1)
        }
        let alert = UIAlertController(title: L("💡 需要一點靈感嗎？"), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("🎬 看廣告拿提示"), style: .default) { [weak self, weak alert] _ in
            alert?.dismiss(animated: true) { self?.showRewardedAd(then: give) }
        })
        alert.addAction(UIAlertAction(title: purchaseActionTitle, style: .default) { [weak self] _ in
            self?.purchaseRemoveAds(then: give)
        })
        alert.addAction(UIAlertAction(title: L("先不用"), style: .cancel) { [weak self] _ in self?.endModal() })
        presenter.present(alert, animated: true)
    }

    /// 購買免廣告；成功後執行 onPurchased（例如直接給提示）。購買中暫停計時。
    private func purchaseRemoveAds(then onPurchased: (() -> Void)?) {
        isModalActive = true
        isPurchasing = true
        Task { [weak self] in
            let outcome = await PremiumStore.shared.purchase()
            guard let self else { return }
            self.isPurchasing = false
            self.endModal()
            switch outcome {
            case .purchased:
                self.layout()
                self.showInfoAlert(title: L("🎉 感謝支持！"),
                                   message: L("廣告已經全部移除，提示也直接拿。祝你拼得開心！"),
                                   then: onPurchased)
            case .pending:
                self.showInfoAlert(title: L("購買處理中"),
                                   message: L("這筆購買需要核准（例如家長同意），完成後會自動移除廣告。"))
            case .cancelled:
                break
            case .failed(let reason):
                self.showInfoAlert(title: L("購買沒有完成"), message: reason)
            }
        }
    }

    private func restoreRemoveAds() {
        isModalActive = true
        isPurchasing = true
        Task { [weak self] in
            let restored = await PremiumStore.shared.restore()
            guard let self else { return }
            self.isPurchasing = false
            self.endModal()
            if restored {
                self.layout()
                self.showInfoAlert(title: L("已恢復購買"), message: L("已恢復購買，不會再有廣告。"))
            } else {
                self.showInfoAlert(title: L("恢復購買"), message: L("這個 Apple 帳號沒有找到移除廣告的購買紀錄。"))
            }
        }
    }

    /// 放棄、看結果：每一塊移到正解位置，接著結算
    private func revealSolution(outcome: RoundOutcome) {
        guard case .playing = phase, !isTransitioning else { return }
        if tutorialStep != nil { finishTutorial() }
        isTransitioning = true
        if isRankedRun {
            // 闖關：放棄、超時當下就清掉進度，動畫中關掉 App 也不能回來繼續這一關
            CampaignStore.clear(mode: mode)
        }
        timerRunning = false
        drag = nil
        preview.isHidden = true
        occupancy = Array(repeating: nil, count: n * n)
        for piece in pieces {
            piece.removeAction(forKey: "move")
            piece.removeAction(forKey: "scale")
            piece.zRotation = 0
            piece.snapToSolution()
            setOccupancy(piece, piece.pieceID)
            let move = SKAction.group([
                .move(to: center(of: piece, at: piece.solutionOrigin), duration: 0.35),
                .scale(to: 1, duration: 0.35),
            ])
            move.timingMode = .easeInEaseOut
            piece.run(move, withKey: "move")
        }
        hintLayer.run(.fadeOut(withDuration: 0.3))
        run(.sequence([
            .wait(forDuration: 0.6),
            .run { [weak self] in self?.finishRound(outcome) },
        ]), withKey: "reveal")
    }

    /// 先跳 Alert 確認；requiresAd 時要看完獎勵廣告才執行（廣告開關來自 GameConfig）
    private func confirmWithAd(title: String, message: String, confirmTitle: String,
                               cancelTitle: String? = nil, requiresAd: Bool,
                               onCancel: (() -> Void)? = nil, onRewarded: @escaping () -> Void) {
        let proceed: () -> Void = { [weak self] in
            guard let self else { return }
            if requiresAd {
                self.showRewardedAd(then: onRewarded)
            } else {
                self.endModal()
                onRewarded()
            }
        }
        guard let presenter = topViewController() else {
            proceed()
            return
        }
        isModalActive = true
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: cancelTitle ?? L("取消"), style: .cancel) { [weak self] _ in
            self?.endModal()
            onCancel?()
        })
        alert.addAction(UIAlertAction(title: confirmTitle, style: .default) { [weak alert] _ in
            alert?.dismiss(animated: true, completion: proceed)
        })
        presenter.present(alert, animated: true)
    }

    private func showInfoAlert(title: String, message: String, then action: (() -> Void)? = nil) {
        guard let presenter = topViewController() else { action?(); return }
        isModalActive = true
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("好"), style: .default) { [weak self] _ in
            self?.endModal()
            action?()
        })
        presenter.present(alert, animated: true)
    }

    /// SDK 確認取得獎勵且廣告關閉後才執行 action；取消不扣提示次數。
    private func showRewardedAd(then action: @escaping () -> Void) {
        isModalActive = true
        isAdPlaying = true
        Services.ads.showRewardedAd { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isAdPlaying = false
                self.endModal()
                switch result {
                case .earned: action()
                case .cancelled: break
                case .unavailable:
                    self.showInfoAlert(title: L("廣告尚未準備好"), message: L("目前無法播放廣告，請確認網路連線後稍後再試。這次不會用掉提示。"))
                }
            }
        }
    }

    private func endModal() {
        isModalActive = false
        lastUpdateTime = nil
    }

    private func topViewController() -> UIViewController? {
        var vc = view?.window?.rootViewController
        while let presented = vc?.presentedViewController { vc = presented }
        return vc
    }

    // MARK: - 觸控

    private func pieceHit(at p: CGPoint) -> PieceNode? {
        for piece in pieces.sorted(by: { $0.zPosition > $1.zPosition }) {
            let local = piece.convert(p, from: self)
            if piece.locked { continue }   // 預排板塊不能動
            let padding: CGFloat = piece.isPlaced ? 0 : 10 / max(piece.xScale, 0.01)
            if piece.hitTest(local: local, padding: padding) { return piece }
        }
        return nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, !isModalActive else { return }
        let p = touch.location(in: self)

        if pressedButton == nil, drag == nil,
           let button = activeButtons.first(where: { $0.isEnabled && $0.hit(p, in: self) }) {
            pressedButton = button
            button.setPressed(true)
            return
        }

        if awaitingStart, case .playing = phase, pressedButton == nil, !isTransitioning {
            startPuzzleTapped()   // 開局卡片：點一下就開始
            return
        }
        guard case .playing = phase, drag == nil, pressedButton == nil, !isTransitioning,
              !awaitingStart else { return }   // 還在決定要不要玩：不能拖曳
        guard let piece = pieceHit(at: p) else { return }
        let origin = piece.gridOrigin
        setOccupancy(piece, nil)
        piece.gridOrigin = nil
        piece.removeAction(forKey: "move")
        piece.zPosition = 1000
        drag = Drag(piece: piece, touch: touch, start: p, fromOrigin: origin)
        lastSnapTarget = nil
        feedback.prepareHaptics()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var d = drag, touches.contains(d.touch) else { return }
        let p = d.touch.location(in: self)
        let piece = d.piece

        if !d.moved {
            guard hypot(p.x - d.start.x, p.y - d.start.y) > 8 else { return }
            d.moved = true
            let s = max(piece.xScale, 0.01)
            var offset = CGPoint(x: (piece.position.x - d.start.x) / s,
                                 y: (piece.position.y - d.start.y) / s)
            if d.fromOrigin == nil { offset.y += cellSize * 0.8 } // 從上方拿起時往上抬，避免手指擋住
            d.offset = offset
            piece.run(.scale(to: 1, duration: 0.1), withKey: "scale")
            feedback.pick()
        }

        piece.position = CGPoint(x: p.x + d.offset.x, y: p.y + d.offset.y)
        drag = d
        updatePreview(for: piece)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let button = pressedButton {
            pressedButton = nil
            button.setPressed(false)
            if let touch = touches.first, button.hit(touch.location(in: self), in: self) {
                feedback.tap()
                button.action()
            }
            return
        }

        guard let d = drag, touches.contains(d.touch) else { return }
        drag = nil
        preview.isHidden = true
        let piece = d.piece
        piece.removeAction(forKey: "scale")
        topZ += 1
        piece.zPosition = topZ

        if !d.moved {
            handleTap(on: piece, fromOrigin: d.fromOrigin)
            return
        }

        if let target = snapTarget(for: piece) {
            place(piece, at: target)
        } else {
            feedback.drop()
            returnToTray(piece)
        }
    }

    private func handleTap(on piece: PieceNode, fromOrigin: Cell?) {
        guard mode.allowsRotation else {
            // 簡單模式不能旋轉：輕輕晃一下，放回原處
            piece.run(.sequence([
                .rotate(toAngle: 0.08, duration: 0.05),
                .rotate(toAngle: -0.08, duration: 0.08),
                .rotate(toAngle: 0, duration: 0.05),
            ]))
            feedback.denied()
            if let origin = fromOrigin { place(piece, at: origin, playFeedback: false) }
            return
        }

        // 普通模式：順時針轉 90°
        piece.rotateCW()
        piece.zRotation = .pi / 2
        piece.run(.rotate(toAngle: 0, duration: 0.14, shortestUnitArc: true))
        feedback.rotate()
        if tutorialStep == .rotate { advanceTutorial() }
        if fromOrigin != nil {
            if let target = snapTarget(for: piece) {
                place(piece, at: target, playFeedback: false)
            } else {
                returnToTray(piece)
            }
        } else {
            saveBoard()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let button = pressedButton {
            pressedButton = nil
            button.setPressed(false)
            return
        }
        guard let d = drag, touches.contains(d.touch) else { return }
        drag = nil
        preview.isHidden = true
        topZ += 1
        d.piece.zPosition = topZ
        if let origin = d.fromOrigin, fits(d.piece, at: origin) {
            place(d.piece, at: origin, playFeedback: false)
        } else {
            returnToTray(d.piece)
        }
    }
}
