//
//  GameViewController.swift
//  Match3
//
//  Created by nison chen on 2026/1/6.
//
import UIKit
import KTCore

final class GameViewController: UIViewController, BoardViewDelegate, UIGestureRecognizerDelegate {
    private let engine: GameEngine

    private var selected: Pos? = nil
    private var swipeStartPos: Pos? = nil
    private var swipeStartCenter: CGPoint? = nil
    private var swipeAnchorLocation: CGPoint? = nil
    private var swipeStartTime: TimeInterval?
    private var swipeTimer: Timer?
    private let specialKindOrder: [TileKind] = [.bolt, .drop, .heart, .leaf, .star, .diamond]
    private var specialCycleTimer: Timer?
    private var specialCycleIndex: Int = 0
    private var currentSpecialDisplayKind: TileKind = .bolt
    private var lastSpecialPosition: Pos? = nil
    private var needsSpecialRefresh = false

    // Top
    private let pauseButton = UIButton(type: .system)
    private let gearButton = UIButton(type: .system)
    private let titleLabel = UILabel()

    // Score card
    private let scoreLabel = UILabel()
    private let highTitleLabel = UILabel()
    private let highScoreLabel = UILabel()
    private let progress = UIProgressView(progressViewStyle: .default)
    private let targetLabel = UILabel()
    private var targetCountLabels: [TileKind: UILabel] = [:]
    private var targetIconViews: [TileKind: UIImageView] = [:]
    private weak var searchButton: UIButton?
    private weak var searchBadge: UILabel?
    private let baseTimeLimit: Double = 30
    private var timeRemaining: Double = 30
    private var timeEndDate: Date?
    private var timeDisplayLink: CADisplayLink?
    private var pendingTimeOver = false
    private var timeWarningActive = false
    private var isTimerPaused = false
    private var pausedTimeRemaining: Double = 0
    private var levelIntroView: UIVisualEffectView?
    private var levelIntroTimer: Timer?
    private var hasShownInitialIntro = false
    /// 從殘局繼續：第一關倒數從這個秒數開始（用完就清掉）
    private var resumeTimeRemaining: Double?
    /// 這局已經結束（時間到、顯示結果）：不再存殘局
    private var isFinished = false
    /// 嵌入動物拼拼：沒有 Match3 首頁，返回就是離開遊戲，並且會存殘局
    private var isEmbedded: Bool { engine.onExit != nil }

    // Board
    private let boardCard = UIView()
    private lazy var boardView = BoardView(engine: engine)

    // Booster bar
    private let boosterStack = UIStackView()
    /// 消除／交換動畫進行中：倒數暫停（動畫跑完才繼續）
    private var isAnimating = false {
        didSet { if isAnimating != oldValue { setTimerHold(isAnimating, .animation) } }
    }
    /// 倒數暫停的原因：任何一個還在，倒數就停著；全部解除才繼續
    private enum TimerHold: Hashable { case animation, background, settings, host, help }
    private var timerHolds: Set<TimerHold> = []
    private var isShowingNoMovesAlert = false
    private var swipeDidSwap = false
    private var touchDownStartPos: Pos?
    private var isTouchDownLocked = false
    private var disabledPopGestures: [UIGestureRecognizer] = []
    private var hintTimer: Timer?
    private var hintExpiresAt: Date?
    private let matchHapticGenerator = UIImpactFeedbackGenerator(style: .rigid)
    private let soundPlayer = SoundEffectPlayer()
    private var comboChainLevel = 0
    private var isComboChainActive = false
    private var shouldForceComboSoundOnce = false
    
    private lazy var panGR: UIPanGestureRecognizer = {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleBoardPan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        return pan
    }()
    
    private lazy var tapGR: UITapGestureRecognizer = {
        let g = UITapGestureRecognizer(target: self, action: #selector(handleBoardTap(_:)))
        g.cancelsTouchesInView = false
        g.delegate = self
        g.numberOfTapsRequired = 1
        g.numberOfTouchesRequired = 1
        g.delaysTouchesBegan = false
        g.delaysTouchesEnded = false
        return g
    }()

    private lazy var touchDownGR: UILongPressGestureRecognizer = {
        let g = UILongPressGestureRecognizer(target: self, action: #selector(handleTouchDown(_:)))
        g.minimumPressDuration = 0
        g.cancelsTouchesInView = false
        g.delegate = self
        g.allowableMovement = 999 // 我們只要 began 的那一下
        return g
    }()


    init(engine: GameEngine, resumeTimeRemaining: Double? = nil) {
        self.engine = engine
        self.resumeTimeRemaining = resumeTimeRemaining
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.background

        matchHapticGenerator.prepare()

        setupTopBar()
        setupScoreCard()
        setupBoard()
        setupBoosters()

        refreshHUD()
        boardView.specialDisplayKind = currentSpecialDisplayKind
        boardView.reload()
        updateSpecialCycleState()

        // 淺色／深色切換：計分卡上的小圖重畫（盤面的底色會自己換）
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (controller: GameViewController, _: UITraitCollection) in
            controller.refreshHUD()
        }

        // 離開 App（進背景、拉下控制中心、切換 App）時倒數暫停；嵌入時順便存殘局
        NotificationCenter.default.addObserver(self, selector: #selector(appWillResignActive),
                                               name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    /// 新手教學說明頁：開著的時候倒數暫停，關掉才繼續
    private func showHelp() {
        guard let make = engine.makeHelpPage, presentedViewController == nil else { return }
        setTimerHold(true, .help)
        let page = make { [weak self] in
            self?.dismiss(animated: true) { self?.setTimerHold(false, .help) }
        }
        present(page, animated: true)
    }

    @objc private func appWillResignActive() {
        setTimerHold(true, .background)
        saveProgressIfNeeded()
    }

    @objc private func appDidBecomeActive() {
        setTimerHold(false, .background)
    }

    /// 加上／解除一個暫停原因。第一個原因出現時暫停，最後一個解除時恢復。
    private func setTimerHold(_ on: Bool, _ hold: TimerHold) {
        if on {
            guard timerHolds.insert(hold).inserted else { return }
            if timerHolds.count == 1 { pauseLevelTimerIfNeeded() }
        } else {
            guard timerHolds.remove(hold) != nil else { return }
            if timerHolds.isEmpty { resumeLevelTimerIfNeeded() }
        }
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        disableSystemBackGesture()
        if !hasShownInitialIntro {
            hasShownInitialIntro = true
            showLevelIntroAndStart()
        }
        AudioManager.shared.playGameMusic()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        restoreSystemBackGesture()
    }

    // MARK: UI Setup

    private func setupTopBar() {
        pauseButton.setImage(UIImage(systemName: "arrowshape.turn.up.backward"), for: .normal)
        pauseButton.tintColor = Palette.secondaryText
        styleCircleButton(pauseButton)
        pauseButton.addTarget(self, action: #selector(onBack), for: .touchUpInside)

        gearButton.setImage(UIImage(systemName: "gearshape.fill"), for: .normal)
        gearButton.tintColor = Palette.secondaryText
        styleCircleButton(gearButton)
        gearButton.addTarget(self, action: #selector(onSettings), for: .touchUpInside)

        titleLabel.text = "Level \(engine.level)"
        titleLabel.font = UIFont.systemFont(ofSize: 34, weight: .bold)
        titleLabel.textColor = Palette.text
        titleLabel.textAlignment = .center

        [pauseButton, gearButton, titleLabel].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }

        // 嵌入動物拼拼：左上角換成跟動物拼拼一樣的「☰ 主畫面」，右上角不放設定。
        // 原本的兩顆圓鈕藏起來，只留著當版面的定位（中心對齊動物拼拼按鈕的高度）
        let usesHostButton = engine.homeButtonTitle != nil
        if let title = engine.homeButtonTitle {
            pauseButton.isHidden = true
            gearButton.isHidden = true
            let home = HomeMenuButton(title: title) { [weak self] in self?.onBack() }
            home.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(home)
            NSLayoutConstraint.activate([
                home.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor,
                                              constant: HomeMenuButtonStyle.leadingInset),
                home.centerYAnchor.constraint(equalTo: pauseButton.centerYAnchor),
                home.widthAnchor.constraint(equalToConstant: HomeMenuButtonStyle.size.width),
                home.heightAnchor.constraint(equalToConstant: HomeMenuButtonStyle.size.height),
            ])
        }
        // 右上角：新手教學（外層有給說明頁才顯示）
        if engine.makeHelpPage != nil {
            let help = HomeMenuButton(title: engine.helpButtonTitle) { [weak self] in self?.showHelp() }
            help.accessibilityLabel = "新手教學"
            help.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(help)
            NSLayoutConstraint.activate([
                help.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor,
                                               constant: -HomeMenuButtonStyle.leadingInset),
                help.centerYAnchor.constraint(equalTo: pauseButton.centerYAnchor),
                help.widthAnchor.constraint(equalToConstant: HomeMenuButtonStyle.helpSize.width),
                help.heightAnchor.constraint(equalToConstant: HomeMenuButtonStyle.helpSize.height),
            ])
        }
        // 圓鈕 48pt：上緣 -2 時中心剛好在安全區域下 22pt（跟動物拼拼一樣）
        let topInset: CGFloat = usesHostButton ? HomeMenuButtonStyle.centerFromTop - 24 : 10

        NSLayoutConstraint.activate([
            pauseButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: topInset),
            pauseButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            pauseButton.widthAnchor.constraint(equalToConstant: 48),
            pauseButton.heightAnchor.constraint(equalToConstant: 48),

            gearButton.topAnchor.constraint(equalTo: pauseButton.topAnchor),
            gearButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            gearButton.widthAnchor.constraint(equalToConstant: 48),
            gearButton.heightAnchor.constraint(equalToConstant: 48),

            titleLabel.centerYAnchor.constraint(equalTo: pauseButton.centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: pauseButton.trailingAnchor, constant: 10),
            titleLabel.trailingAnchor.constraint(equalTo: gearButton.leadingAnchor, constant: -10),
        ])
    }

    private func setupScoreCard() {
        let card = UIView()
        card.backgroundColor = Palette.surface
        card.layer.cornerRadius = 26
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = Palette.elegant ? 0 : 0.06   // 典雅版：不要陰影
        card.layer.shadowRadius = 16
        card.layer.shadowOffset = CGSize(width: 0, height: 10)

        let scoreTitle = makeCaption("SCORE")

        scoreLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)

        scoreLabel.textColor = Palette.text
        targetLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        targetLabel.textAlignment = .right
        targetLabel.textColor = Palette.text

        progress.tintColor = Palette.progress
        progress.trackTintColor = Palette.track
        progress.layer.cornerRadius = 6
        progress.clipsToBounds = true
        progress.transform = CGAffineTransform(scaleX: 1, y: 3.5)
        progress.isHidden = engine.isUntimed   // 不限時：不顯示時間條

        highTitleLabel.text = "HIGH"
        highTitleLabel.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        highTitleLabel.textColor = Palette.secondaryText

        highScoreLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        highScoreLabel.textColor = Palette.secondaryText

        let left = UIStackView(arrangedSubviews: [scoreTitle, scoreLabel, highTitleLabel, highScoreLabel])
        left.axis = .vertical
        left.spacing = 4

        let targetCountsRow = UIStackView()
        targetCountsRow.axis = .horizontal
        targetCountsRow.spacing = 8
        targetCountsRow.alignment = .center
        targetCountsRow.distribution = .equalSpacing

        for kind in TileKind.allCases {
            let icon = UIImageView(image: tileIcon(for: kind))
            icon.tintColor = Palette.text
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 24),
                icon.heightAnchor.constraint(equalToConstant: 24),
            ])
            targetIconViews[kind] = icon

            let countLabel = UILabel()
            countLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
            countLabel.textColor = Palette.text
            countLabel.textAlignment = .center
            countLabel.text = "0"
            targetCountLabels[kind] = countLabel

            let stack = UIStackView(arrangedSubviews: [icon, countLabel])
            stack.axis = .vertical
            stack.alignment = .center
            stack.spacing = 4
            targetCountsRow.addArrangedSubview(stack)
        }

        let right = UIStackView(arrangedSubviews: [targetLabel, targetCountsRow])
        right.axis = .vertical
        right.spacing = 6
        right.alignment = .trailing

        let topRow = UIStackView(arrangedSubviews: [left, UIView(), right])
        topRow.axis = .horizontal
        topRow.alignment = .top

        [card, topRow, progress].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
        }

        view.addSubview(card)
        card.addSubview(topRow)
        card.addSubview(progress)
        card.addSubview(progress)

        right.setCustomSpacing(11, after: targetLabel)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: pauseButton.bottomAnchor, constant: 16),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            card.heightAnchor.constraint(equalToConstant: 160),

            topRow.topAnchor.constraint(equalTo: card.topAnchor, constant: 23),
            topRow.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            topRow.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),

            progress.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            progress.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
            progress.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28),
        ])
    }

    private func setupBoard() {
        boardCard.backgroundColor = Palette.boardSurface
        // 棋盤（含消除動畫的截圖）一律用淺色，深色模式只有外面的背景變深
        boardCard.overrideUserInterfaceStyle = Palette.elegant ? .light : .unspecified
        boardCard.layer.cornerRadius = 32
        boardCard.layer.shadowColor = UIColor.black.cgColor
        boardCard.layer.shadowOpacity = Palette.elegant ? 0 : 0.07   // 典雅版：不要陰影
        boardCard.layer.shadowRadius = 18
        boardCard.layer.shadowOffset = CGSize(width: 0, height: 12)

        boardView.delegate = self
        
        boardView.addGestureRecognizer(panGR)
        
        
        boardView.addGestureRecognizer(touchDownGR)

        boardView.addGestureRecognizer(tapGR)
        // 你的 panGR 原本就有，確保它也在 boardView 上


        [boardCard, boardView].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
        }
        view.addSubview(boardCard)
        boardCard.addSubview(boardView)

        NSLayoutConstraint.activate([
            boardCard.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 240),
            boardCard.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            boardCard.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            boardCard.heightAnchor.constraint(equalTo: boardCard.widthAnchor),

            boardView.topAnchor.constraint(equalTo: boardCard.topAnchor, constant: 14),
            boardView.leadingAnchor.constraint(equalTo: boardCard.leadingAnchor, constant: 14),
            boardView.trailingAnchor.constraint(equalTo: boardCard.trailingAnchor, constant: -14),
            boardView.bottomAnchor.constraint(equalTo: boardCard.bottomAnchor, constant: -14),
        ])
    }

    private func setupBoosters() {
        boosterStack.axis = .horizontal
        boosterStack.spacing = 18
        boosterStack.distribution = .equalCentering
        boosterStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(boosterStack)

        boosterStack.addArrangedSubview(searchItem())

        NSLayoutConstraint.activate([
            boosterStack.topAnchor.constraint(equalTo: boardCard.bottomAnchor, constant: 26),
            boosterStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            boosterStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            boosterStack.heightAnchor.constraint(equalToConstant: 88),
        ])
    }

    private func searchItem() -> UIView {
        let container = UIStackView()
        container.axis = .vertical
        container.alignment = .center
        container.spacing = 8

        let btn = UIButton(type: .system)
        styleCircleButton(btn, size: 62)
        btn.setImage(UIImage(systemName: "magnifyingglass"), for: .normal)
        btn.tintColor = Palette.text
        btn.addTarget(self, action: #selector(onSearchTap), for: .touchUpInside)
        searchButton = btn

        // 有次數限制時：按鈕右上角標剩下幾次
        let badge = UILabel()
        badge.font = UIFont.systemFont(ofSize: 13, weight: .bold)
        badge.textAlignment = .center
        badge.textColor = Palette.onAccent
        badge.backgroundColor = Palette.accentPurple
        badge.layer.cornerRadius = 11
        badge.layer.masksToBounds = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        btn.addSubview(badge)
        NSLayoutConstraint.activate([
            badge.centerXAnchor.constraint(equalTo: btn.trailingAnchor, constant: -6),
            badge.centerYAnchor.constraint(equalTo: btn.topAnchor, constant: 6),
            badge.heightAnchor.constraint(equalToConstant: 22),
            badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 22),
        ])
        searchBadge = badge

        let label = makeCaption("SEARCH")
        label.textAlignment = .center

        container.addArrangedSubview(btn)
        container.addArrangedSubview(label)
        updateSearchBadge()
        return container
    }

    // MARK: Board delegate

    func boardViewDidTapCell(_ pos: Pos) {
        if let tile = engine.tile(at: pos), tile.isSpecial {
            soundPlayer.playSpecial()
            matchHapticGenerator.prepare()
            matchHapticGenerator.impactOccurred(intensity: 0.9)
            clearSelectionUI()              // ✅ 點到特殊也先清掉黃框
            handleSpecialActivation()
            return
        }

        // 尚未選取：就選取
        guard let s = selected else {
            selected = pos
            boardView.selected = pos
            return
        }

        // ✅ 點同一格：取消選取
        if s == pos {
            clearSelectionUI()
            return
        }

        // ✅ 點第二格：不管成敗，都要清掉選取效果
        clearSelectionUI()

        // 若不相鄰：我建議改成「改選第二格」比較順手
        // 但你也可以選擇直接 return（完全不留黃框）
        if !engine.canSwap(s, pos) {
            selected = pos
            boardView.selected = pos
            return
        }

        attemptSwap(between: s, and: pos)
    }

    
    @objc private func handleBoardPan(_ gesture: UIPanGestureRecognizer) {
        let location = gesture.location(in: boardView)

        switch gesture.state {
            
        case .began:
            let location = gesture.location(in: boardView)
//            if isTouchDownLocked, let p = touchDownStartPos {
//                swipeStartPos = p
//                inDbg("PAN began use locked startPos=\(p)")
//            } else {
//                swipeStartPos = boardView.startPosition(at: location) ?? boardView.nearestPosition(to: location)
//                inDbg("PAN began fallback startPos=\(String(describing: swipeStartPos))")
//            }

            if isTouchDownLocked, let p = touchDownStartPos {
                swipeStartPos = p
                print("🟧 PAN began use locked startPos=\(p)")
            } else {
                swipeStartPos = boardView.startPosition(at: location) ?? boardView.nearestPosition(to: location)
                print("🟧 PAN began fallback startPos=\(String(describing: swipeStartPos))")
            }


        case .changed:
//            print("[\(Date().timeIntervalSince1970)]:handleBoardPan.changed")
            guard let startPos = swipeStartPos else { return }

            let t = gesture.translation(in: boardView)
            let v = gesture.velocity(in: boardView)

            let absTx = abs(t.x), absTy = abs(t.y)
            let absVx = abs(v.x), absVy = abs(v.y)
            inDbg("PAN changed startPos=\(startPos) translation=\(t) velocity=\(v)")

            // ✅ 距離門檻：不用太大（你想要輕滑也有效）
            let distThreshold = max(6, boardView.cellSize() * 0.18)

            // ✅ 速度門檻：輕滑通常距離小但速度高
            // 你可以把 650~900 調一調：越小越敏感、越容易誤觸
//            let velThreshold: CGFloat = 750

            // 先決定主要方向（用速度輔助判斷）
            let preferHorizontal =
                (absVx > absVy * 1.05) || (absTx > absTy * 1.05)

            
            let cell = boardView.cellSize()
            let minDrag = max(6, cell * 0.22)          // 你之前 0.32 太硬；0.22 比較像三消
            let velThreshold: CGFloat = 900
            let minFlickDrag: CGFloat = 6              // flick 至少也要動一點點


            // 軸向優勢：避免斜滑誤判
            let horizontalDominant = absTx > absTy * 1.15
            let verticalDominant   = absTy > absTx * 1.15

            var dir: (dr: Int, dc: Int)?

            if horizontalDominant {
                if absTx >= minDrag || (absVx >= velThreshold && absTx >= minFlickDrag) {
                    dir = (0, t.x >= 0 ? 1 : -1)
                }
            } else if verticalDominant {
                if absTy >= minDrag || (absVy >= velThreshold && absTy >= minFlickDrag) {
                    dir = (t.y >= 0 ? 1 : -1, 0)
                }
            }

            guard let dir else { return }
            guard let startPos = swipeStartPos else { return }
            if swipeDidSwap { return }
            inDbg("PAN choose dir dr=\(dir.dr) dc=\(dir.dc) because thresholds passed")

            let target = Pos(r: startPos.r + dir.dr, c: startPos.c + dir.dc)
            inDbg("PAN target=\(target) from startPos=\(startPos)")
            guard engine.isValid(target) else { return }   // ✅ 這行很關鍵
            if !engine.isValid(target) {
                inDbg("PAN abort: target out of range → \(target)")
                return
            }

            attemptSwap(between: startPos, and: target)
            swipeDidSwap = true


        case  .cancelled, .failed:
            // ✅ 補刀：如果整段滑動距離都很小，changed 沒觸發
            // 但 ending 的瞬間速度很高，依然算一次甩動
            if let startPos = swipeStartPos {
                let v = gesture.velocity(in: boardView)
                let absVx = abs(v.x), absVy = abs(v.y)

                let velThreshold: CGFloat = 850  // ended 時可以稍微嚴格點避免誤觸

                var dir: (dr: Int, dc: Int)?
                if absVx > absVy {
                    if absVx >= velThreshold { dir = (0, v.x > 0 ? 1 : -1) }
                } else {
                    if absVy >= velThreshold { dir = (v.y > 0 ? 1 : -1, 0) }
                }

                if let dir {
                    let target = Pos(r: startPos.r + dir.dr, c: startPos.c + dir.dc)
                    if target.r >= 0, target.r < engine.rows, target.c >= 0, target.c < engine.cols {
                        attemptSwap(between: startPos, and: target)
                    }
                }
            }

            swipeStartPos = nil
        case .ended:
//            print("[\(Date().timeIntervalSince1970)]:handleBoardPan.ended")
            defer {
                swipeStartPos = nil
                swipeStartCenter = nil
                swipeAnchorLocation = nil
                swipeStartTime = nil
                swipeDidSwap = false
            }

            guard !isAnimating else { return }
            guard swipeDidSwap == false else { return }
            guard let startPos = swipeStartPos else { return }

            let cell = boardView.cellSize()
            let t = gesture.translation(in: boardView)
            let v = gesture.velocity(in: boardView)

            let absTx = abs(t.x), absTy = abs(t.y)
            let absVx = abs(v.x), absVy = abs(v.y)

            // ✅ 輕滑門檻：比 changed 小，但仍要「方向明確」
            let lightDrag = max(4, cell * 0.10)          // 很短也吃（你要的）
            let dominanceRatio: CGFloat = 1.35           // 方向要更明確，避免斜滑
            let lightFlickVel: CGFloat = 650             // 速度也可觸發（但仍需一點位移）
            let minLightFlickDrag: CGFloat = 4

            var dir: (dr: Int, dc: Int)?

            // 方向很明確的短距離
            if absTx >= lightDrag, absTx > absTy * dominanceRatio {
                dir = (0, t.x >= 0 ? 1 : -1)
            } else if absTy >= lightDrag, absTy > absTx * dominanceRatio {
                dir = (t.y >= 0 ? 1 : -1, 0)
            }
            // 或者：短甩（速度足夠），也接受
            else if absVx >= lightFlickVel, absTx >= minLightFlickDrag, absTx > absTy * 1.15 {
                dir = (0, v.x >= 0 ? 1 : -1)
            } else if absVy >= lightFlickVel, absTy >= minLightFlickDrag, absTy > absTx * 1.15 {
                dir = (v.y >= 0 ? 1 : -1, 0)
            }

            guard let dir else { return }

            let target = Pos(r: startPos.r + dir.dr, c: startPos.c + dir.dc)
            guard engine.isValid(target) else { return }   // ✅ 這行很關鍵
            attemptSwap(between: startPos, and: target)

        default:
            break
        }
    }



    // MARK: Actions

    @objc private func onBack() {
        if isEmbedded {
            // 嵌入動物拼拼：存殘局後離開遊戲
            saveProgressIfNeeded()
            engine.onExit?()
            return
        }
        navigationController?.popViewController(animated: true)
    }

    @objc private func onSettings() {
        let vc = SettingsViewController()
        vc.modalPresentationStyle = .pageSheet
        setTimerHold(true, .settings)
        vc.onDismiss = { [weak self] in
            self?.setTimerHold(false, .settings)
        }
        present(vc, animated: true)
    }

    private func presentResult() {
        soundPlayer.playGameOver()
        isFinished = true
        if isEmbedded { Match3SaveStore.clear() }   // 這局結束了，沒有殘局
        engine.onGameOver?(engine.score)   // 嵌入動物拼拼時：上傳排行榜
        let vc = ResultViewController(engine: engine)
        vc.onRestart = { [weak self] in
            guard let self else { return }
            self.isFinished = false
            self.engine.startNewGame(level: 1)
            self.titleLabel.text = "Level \(self.engine.level)"
            self.refreshHUD()
            self.boardView.reload()
            self.updateSpecialCycleState()
            self.dismiss(animated: true) { [weak self] in
                self?.showLevelIntroAndStart()
            }
        }
        vc.onBackToHome = { [weak self] in
            guard let self else { return }
            if self.isEmbedded {
                self.engine.onExit?()   // 外層會連同結果頁一起關掉
                return
            }
            self.dismiss(animated: true)
            self.navigationController?.popViewController(animated: true)
        }
        vc.modalPresentationStyle = .fullScreen
        present(vc, animated: true)
    }

    private func refreshHUD() {
        scoreLabel.text = "\(engine.score)"
        highScoreLabel.text = "\(engine.bestScore)"
        targetLabel.text = "TARGET x \(engine.targetCount)"
        let limit = currentTimeLimit()
        updateTimeProgress()
        updateTimeWarningState()
        for kind in TileKind.allCases {
            targetCountLabels[kind]?.text = "\(engine.clearedCount(for: kind))"
            targetIconViews[kind]?.image = tileIcon(for: kind)   // 每關換圖示
        }
        updateSearchBadge()
    }

    /// 圖示：外層提供的圖片（動物頭貼），沒有就用內建 SF Symbol
    /// 畫小圖用的外觀：還沒放進視窗前用 App 視窗的外觀
    private var currentTraits: UITraitCollection {
        view.window?.traitCollection ?? UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.traitCollection }.first ?? traitCollection
    }

    /// size：顯示的大小（pt），頭貼底色的圓角才會剛好 3
    func tileIcon(for kind: TileKind, size: CGFloat = 24) -> UIImage? {
        if let artwork = engine.artwork(for: kind) {
            return kind.artworkBadge(artwork, size: size, traits: currentTraits)   // 跟盤面一樣有底色
        }
        return UIImage(systemName: kind.systemImageName)
    }

    // MARK: UI helpers

    private func styleCircleButton(_ btn: UIButton, size: CGFloat = 48) {
        btn.backgroundColor = Palette.surface
        btn.layer.cornerRadius = size / 2
        btn.layer.shadowColor = UIColor.black.cgColor
        btn.layer.shadowOpacity = Palette.elegant ? 0 : 0.05   // 典雅版：不要陰影
        btn.layer.shadowRadius = 10
        btn.layer.shadowOffset = CGSize(width: 0, height: 6)
        btn.layer.masksToBounds = false
        btn.widthAnchor.constraint(equalToConstant: size).isActive = true
        btn.heightAnchor.constraint(equalToConstant: size).isActive = true
    }

    private func makeCaption(_ text: String) -> UILabel {
        let l = UILabel()
        l.text = text
        l.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        l.textColor = Palette.secondaryText
        l.tracking(2)
        return l
    }

    private func handleSpecialActivation() {
        guard !isAnimating else { return }
        let targets = engine.positionsForSpecialActivation(targetKind: currentSpecialDisplayKind)
        guard !targets.isEmpty else { return }

        isComboChainActive = true
        comboChainLevel = 0
        shouldForceComboSoundOnce = true

        specialCycleTimer?.invalidate()
        specialCycleTimer = nil

        isAnimating = true
        boardView.isUserInteractionEnabled = false

        animateSpecialBlast(matches: targets) { [weak self] in
            guard let self else { return }
            // ✅ 保持 isAnimating=true，直接續接 resolve
            self.resolveChain(matches: targets, skipDisappearAnimation: true)
        }
    }
    private func attemptSwap(between a: Pos, and b: Pos) {
        guard engine.canSwap(a, b) else {
            selected = b
            boardView.selected = b
            return
        }
        selected = nil
        boardView.selected = nil

        animateSwap(a: a, b: b) { [weak self] in
            guard let self else { return }

            self.engine.swapTiles(a, b)
            self.boardView.reloadAndLayout()
            self.refreshHUD()
            self.updateSpecialCycleState()

            let matches = self.engine.findAllMatches()
            if matches.isEmpty {
                self.animateSwap(a: a, b: b) {
                    self.engine.swapTiles(a, b)
                    self.boardView.reloadAndLayout()
                    self.refreshHUD()
                    self.updateSpecialCycleState()
                }
            } else {
                self.isComboChainActive = true
                self.comboChainLevel = 0
                self.shouldForceComboSoundOnce = false
                self.engine.registerSwapAttempt()
                self.updateSpecialCycleState()
                self.resolveChain(matches: matches)
            }
        }
    }


    private func updateSpecialCycleState() {
        if isAnimating || boardView.isUserInteractionEnabled == false {
            needsSpecialRefresh = true
            specialCycleTimer?.invalidate()   // ✅ 關鍵：別在動畫期間 reload
            specialCycleTimer = nil
            return
        }

        boardView.specialDisplayKind = currentSpecialDisplayKind

        guard let pos = engine.currentSpecialPosition() else {
            specialCycleTimer?.invalidate()
            specialCycleTimer = nil
            if let last = lastSpecialPosition {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    guard !self.isAnimating, self.boardView.isUserInteractionEnabled else {
                        self.needsSpecialRefresh = true
                        return
                    }
                    self.boardView.updateCell(at: last)
                }
            }
            lastSpecialPosition = nil
            return
        }

        if lastSpecialPosition == nil {
            specialCycleIndex = 0
            currentSpecialDisplayKind = specialKindOrder[0]
            boardView.specialDisplayKind = currentSpecialDisplayKind
        }

        if specialCycleTimer == nil {
            specialCycleTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                self?.advanceSpecialCycle()
            }
        }

        if lastSpecialPosition != pos {
            let previous = lastSpecialPosition
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard !self.isAnimating, self.boardView.isUserInteractionEnabled else {
                    self.needsSpecialRefresh = true
                    return
                }
                if let prev = previous { self.boardView.updateCell(at: prev) }
                self.boardView.updateCell(at: pos)
            }
            lastSpecialPosition = pos
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard !self.isAnimating, self.boardView.isUserInteractionEnabled else {
                    self.needsSpecialRefresh = true
                    return
                }
                self.boardView.updateCell(at: pos)
            }
        }
    }

    private func advanceSpecialCycle() {
        // ✅ 動畫期間不更新 UI（避免 reloadItems 導致 cell 亂跳/重用）
        guard !isAnimating else { return }

        guard engine.currentSpecialPosition() != nil else {
            specialCycleTimer?.invalidate()
            specialCycleTimer = nil
            return
        }

        specialCycleIndex = (specialCycleIndex + 1) % specialKindOrder.count
        currentSpecialDisplayKind = specialKindOrder[specialCycleIndex]
        boardView.specialDisplayKind = currentSpecialDisplayKind

        if let pos = engine.currentSpecialPosition() {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard !self.isAnimating, self.boardView.isUserInteractionEnabled else {
                    self.needsSpecialRefresh = true
                    return
                }
                self.boardView.updateCell(at: pos)
            }
        }
    }

    private func animateSwap(a: Pos, b: Pos, completion: @escaping () -> Void) {
        guard
            let frameA = boardView.frameInBoard(for: a),
            let frameB = boardView.frameInBoard(for: b),
            let tileA = engine.tile(at: a),
            let tileB = engine.tile(at: b)
        else {
            completion()
            return
        }

        // snapshot from model to avoid cell reuse flicker
        let displayKindA = tileA.isSpecial ? currentSpecialDisplayKind : tileA.kind
        let displayKindB = tileB.isSpecial ? currentSpecialDisplayKind : tileB.kind
        let snapA = makeTileSnapshot(kind: displayKindA, frame: frameA, isSpecial: tileA.isSpecial)
        let snapB = makeTileSnapshot(kind: displayKindB, frame: frameB, isSpecial: tileB.isSpecial)

        boardView.addSubview(snapA)
        boardView.addSubview(snapB)

        setCellsHidden(at: [a, b], hidden: true)

        UIView.animate(withDuration: 0.15, delay: 0, options: [.curveEaseInOut]) {
            snapA.frame = frameB
            snapB.frame = frameA
        } completion: { _ in
            snapA.removeFromSuperview()
            snapB.removeFromSuperview()
            self.setCellsHidden(at: [a, b], hidden: false)
            completion()
        }
    }

    private func resolveChain(matches: Set<Pos>, skipDisappearAnimation: Bool = false) {
        // ✅ 交換動畫結束後，isAnimating 仍為 true；這裡要能接續下去
        if !isAnimating {
            isAnimating = true
        }
        boardView.isUserInteractionEnabled = false
        pauseSpecialCycleForAnimation()

        let shouldPlayComboSound = !matches.isEmpty && (isComboChainActive || shouldForceComboSoundOnce)
        if shouldPlayComboSound {
            comboChainLevel += 1
            soundPlayer.playCombo(level: comboChainLevel)
            shouldForceComboSoundOnce = false
        }

        if !matches.isEmpty, skipDisappearAnimation == false {
            matchHapticGenerator.prepare()
            matchHapticGenerator.impactOccurred(intensity: 0.9)
        }
        if !matches.isEmpty {
            engine.recordClearedTiles(matches)
            addTimeBonus()
        }

        let startPipeline = { [weak self] in
            self?.runResolvePipeline(initialMatches: matches)
        }

        if skipDisappearAnimation {
            startPipeline()
        } else {
            animateDisappear(matches: matches) { startPipeline() }
        }
    }




    private func animateSpecialBlast(matches: Set<Pos>, completion: @escaping () -> Void) {
        boardView.layoutIfNeeded()

        var snapshots: [UIView] = []
        var hiddenPositions: [Pos] = []

        for pos in matches {
            guard
                let cell = boardView.cell(at: pos),
                let frame = boardView.frameInBoard(for: pos)
            else { continue }

            let displayKind: TileKind
            if engine.tile(at: pos)?.isSpecial == true {
                displayKind = currentSpecialDisplayKind
            } else {
                displayKind = engine.tile(at: pos)?.kind ?? currentSpecialDisplayKind
            }

            let snap = makeTileSnapshot(kind: displayKind, frame: frame, isSpecial: engine.tile(at: pos)?.isSpecial ?? false)
            boardView.addSubview(snap)
            snapshots.append(snap)

            setCellsHidden(at: [pos], hidden: true)
            hiddenPositions.append(pos)
        }

        guard !snapshots.isEmpty else {
            setCellsHidden(at: hiddenPositions, hidden: true)
            completion()
            return
        }

        // Keyframe shrink keeps the disappear phase punchy so new tiles can spawn sooner.
        UIView.animateKeyframes(withDuration: 0.36, delay: 0, options: [.calculationModeCubic]) {
            UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.35) {
                snapshots.forEach {
                    $0.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
                }
            }

            UIView.addKeyframe(withRelativeStartTime: 0.25, relativeDuration: 0.75) {
                snapshots.forEach {
                    $0.transform = CGAffineTransform(scaleX: 0.05, y: 0.05)
                    $0.alpha = 0
                }
            }
        } completion: { _ in
            snapshots.forEach { $0.removeFromSuperview() }
            completion()
        }
    }

    private func runResolvePipeline(initialMatches: Set<Pos>) {
        // ✅ 新流程：一次把「既有 tile 下落」+「新生成 tile 下落」合併成同一段動畫
        // 先在 model 端算出最終盤面 + 兩種 move
        let preview = self.engine.previewClearGravityAndSpawn(matches: initialMatches)
        let fallMoves = preview.fallMoves
        let spawnMoves = preview.spawnMoves

        self.refreshHUD()
        self.updateSpecialCycleState()

        // 把所有需要參與動畫的格子先藏起來（避免看到舊內容閃一下）
        _ = self.animateCombinedFalls(
            fallMoves: fallMoves,
            spawnMoves: spawnMoves,
            extraHidden: Array(initialMatches)
        ) { [weak self] hiddenPositions in
            guard let self else { return }

            
//            self.engine.applyResolvedBoard(newGrid: preview.newGrid,scoreDelta: preview.scoreDelta,newBest: preview.newBestScore,specialPos:preview.newSpecialPosition)
            self.engine.applyResolvedBoard(
                newGrid: preview.newGrid,
                scoreDelta: preview.scoreDelta,
                specialPos: preview.newSpecialPos,
                pendingSpecialSpawnAfter: preview.pendingSpecialSpawnAfter,
                dirtyRows: preview.dirtyRows,
                dirtyCols: preview.dirtyCols
            )
            
            
            
            UIView.performWithoutAnimation {
                self.boardView.reload()
                self.boardView.layoutIfNeeded()
            }
            self.updateSpecialCycleState()
            self.unhideCells(at: hiddenPositions)
            self.refreshHintsIfActive()
            self.refreshHUD()

            let next = self.engine.findAllMatches()
            if next.isEmpty {
                self.comboChainLevel = 0
                self.isComboChainActive = false
                self.shouldForceComboSoundOnce = false
                self.isAnimating = false
                self.boardView.isUserInteractionEnabled = true
                if self.checkAndHandleLevelComplete() { return }
                self.refreshSpecialIfNeeded()

                let possible = self.engine.countPotentialMatchSwaps()
//                print("🔎 Possible match-making swaps:", possible)
                if possible == 0, self.isLevelActive() {
                    self.presentNoMovesAlertAndReshuffle()
                }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                    guard let self else { return }
                    self.resolveChain(matches: next)
                }
            }
        }
    }


    private func animateDisappear(matches: Set<Pos>, completion: @escaping () -> Void) {
        boardView.layoutIfNeeded()

        var snapshots: [UIView] = []

        for pos in matches {
            guard
                let cell = boardView.cell(at: pos),
                let frame = boardView.frameInBoard(for: pos)
            else { continue }

            let tile = engine.tile(at: pos)
            let displayKind = (tile?.isSpecial == true) ? currentSpecialDisplayKind : (tile?.kind ?? currentSpecialDisplayKind)
            let snap: UIView
            if let tile {
                snap = makeTileSnapshot(kind: displayKind, frame: frame, isSpecial: tile.isSpecial)
            } else {
                let fallback = cell.contentView.snapshotView(afterScreenUpdates: false) ?? UIView(frame: frame)
                fallback.frame = frame
                snap = fallback
            }

            boardView.addSubview(snap)
            snapshots.append(snap)

            setCellsHidden(at: [pos], hidden: true)
        }

        if snapshots.isEmpty { completion(); return }

        UIView.animate(withDuration: 0.16, delay: 0, options: [.curveEaseInOut]) {
            snapshots.forEach {
                $0.transform = CGAffineTransform(scaleX: 0.05, y: 0.05)
                $0.alpha = 0
            }
        } completion: { _ in
            snapshots.forEach { $0.removeFromSuperview() }
            completion()
        }
    }
    /// ✅ 把「既有 tile 下落」與「新生成 tile 從外面掉下來」合併成同一段動畫
    @discardableResult
    private func animateCombinedFalls(
        fallMoves: [GameEngine.FallMove],
        spawnMoves: [GameEngine.SpawnMove],
        extraHidden: [Pos] = [],
        completion: @escaping ([Pos]) -> Void
    ) -> [Pos] {
        if fallMoves.isEmpty, spawnMoves.isEmpty {
            completion(extraHidden)
            return extraHidden
        }

        boardView.layoutIfNeeded()

        var snapshots: [UIView] = []
        var hiddenSet: Set<Pos> = Set(extraHidden)

        // 取得 cell 高度 + step（cellH + spacing）
        let samplePos = (fallMoves.first?.to) ?? (spawnMoves.first?.to) ?? extraHidden.first
        guard let sample = samplePos, let sampleFrame = boardView.frameInBoard(for: sample) else {
            completion(Array(hiddenSet))
            return Array(hiddenSet)
        }
        let cellH = sampleFrame.height
        let spacing: CGFloat = 4
        let step = cellH + spacing

        // 先把需要藏的格子藏起來（避免看到舊內容露出）
        func hide(_ p: Pos) {
            hiddenSet.insert(p)
            setCellsHidden(at: [p], hidden: true)
        }
        extraHidden.forEach { hide($0) }

        // 既有 tile：from -> to
        for m in fallMoves {
            guard
                let fromFrame = boardView.frameInBoard(for: m.from),
                let toFrame = boardView.frameInBoard(for: m.to)
            else { continue }

            let displayKind = m.tile.isSpecial ? currentSpecialDisplayKind : m.tile.kind
            let snap = makeTileSnapshot(kind: displayKind, frame: fromFrame, isSpecial: m.tile.isSpecial)
            boardView.addSubview(snap)
            snapshots.append(snap)

            hide(m.from)
            hide(m.to)

            snap.layer.setValue(NSValue(cgRect: toFrame), forKey: "targetFrame")
            snap.layer.setValue(m.to.r, forKey: "targetRow")
        }

        // 新生成 tile：從上方外面 -> to
        for sm in spawnMoves {
            guard let toFrame = boardView.frameInBoard(for: sm.to) else { continue }

            hide(sm.to)

            guard
                let toFrame = boardView.frameInBoard(for: sm.to),
                let topFrame = boardView.frameInBoard(for: Pos(r: 0, c: sm.to.c))
            else { continue }

            let topY = topFrame.minY

            let startFrame = CGRect(
                x: toFrame.origin.x,
                y: topY - CGFloat(sm.spawnOffsetRows) * step,
                width: toFrame.width,
                height: toFrame.height
            )

            let displayKind = sm.tile.isSpecial ? currentSpecialDisplayKind : sm.tile.kind
            let snap = makeTileSnapshot(kind: displayKind, frame: startFrame, isSpecial: sm.tile.isSpecial)
            snap.transform = CGAffineTransform(scaleX: 0.85, y: 0.85)
            snap.alpha = 0.95
            boardView.addSubview(snap)
            snapshots.append(snap)

            snap.layer.setValue(NSValue(cgRect: toFrame), forKey: "targetFrame")
            snap.layer.setValue(sm.to.r, forKey: "targetRow")
        }

        // ✅ 依序掉落：越下面越早開始，越上面越晚開始（瀑布感）
        let baseDuration: TimeInterval = 0.08
        let perRowDuration: TimeInterval = 0.025
        let perRowDelay: TimeInterval = 0.01
        let options: UIView.AnimationOptions = [.curveEaseInOut] // 不要 easeOut，避免太早「收尾停住」

        let group = DispatchGroup()

        // 先把 snapshot 按「目標 y」排序：目標越下面（y 越大）先動
        let ordered = snapshots.sorted { a, b in
            let ar = (a.layer.value(forKey: "targetRow") as? Int) ?? engine.rows
            let br = (b.layer.value(forKey: "targetRow") as? Int) ?? engine.rows
            if ar == br {
                let ay = (a.layer.value(forKey: "targetFrame") as? NSValue)?.cgRectValue.origin.y ?? 0
                let by = (b.layer.value(forKey: "targetFrame") as? NSValue)?.cgRectValue.origin.y ?? 0
                return ay > by
            }
            return ar > br
        }

        for (idx, snap) in ordered.enumerated() {
            guard let v = snap.layer.value(forKey: "targetFrame") as? NSValue else { continue }
            let target = v.cgRectValue

            // 用距離決定 duration（走越遠掉越久）
            let distance = abs(snap.frame.origin.y - target.origin.y)
            let rowsMoved = max(1, Int(round(distance / step)))
            let duration = baseDuration + TimeInterval(rowsMoved) * perRowDuration

            let targetRow = snap.layer.value(forKey: "targetRow") as? Int ?? (engine.rows - 1)
            let rowOffset = max(0, (engine.rows - 1) - targetRow)
            let delay = TimeInterval(rowOffset) * perRowDelay

            group.enter()
            UIView.animate(withDuration: duration, delay: delay, options: options) {
                snap.frame = target
                snap.transform = .identity
                snap.alpha = 1
            } completion: { _ in
                group.leave()
            }
        }

        group.notify(queue: .main) {
            snapshots.forEach { $0.removeFromSuperview() }
            completion(Array(hiddenSet))
        }


        return Array(hiddenSet)
    }

    private func animateSpawnFalls(spawnMoves: [GameEngine.SpawnMove], completion: @escaping ([Pos]) -> Void) {
        if spawnMoves.isEmpty { completion([]); return }

        boardView.layoutIfNeeded()

        var snapshots: [UIView] = []
        var hiddenPositions: [Pos] = []

        // 取得 cell 高度（用任一格 frame）
        let samplePos = spawnMoves[0].to
        guard let targetFrameSample = boardView.frameInBoard(for: samplePos) else {
            completion([]); return
        }
        let cellH = targetFrameSample.height

        // 估計垂直間距：用 layout 的 minimumLineSpacing（拿不到就先用 10）
        let spacing: CGFloat = 4
        let step = cellH + spacing

        for sm in spawnMoves {
            guard let toFrame = boardView.frameInBoard(for: sm.to) else { continue }

            // 目標 cell 先藏起來（避免看到舊內容）
            setCellsHidden(at: [sm.to], hidden: true)
            hiddenPositions.append(sm.to)

            // 起點在目標 frame 上方 sm.spawnOffsetRows 格
            let startFrame = CGRect(x: toFrame.origin.x,
                                    y: toFrame.origin.y - CGFloat(sm.spawnOffsetRows) * step,
                                    width: toFrame.width,
                                    height: toFrame.height)
            let snap = makeTileSnapshot(kind: sm.tile.kind, frame: startFrame, isSpecial: sm.tile.isSpecial)
            boardView.addSubview(snap)
            snapshots.append(snap)

            // optional：剛生成小一點（像從遠處來），落地回彈
            snap.transform = CGAffineTransform(scaleX: 0.85, y: 0.85)
            snap.alpha = 0.95

            // 存目標 frame
            snap.layer.setValue(NSValue(cgRect: toFrame), forKey: "targetFrame")
        }

        UIView.animate(withDuration: 0.24, delay: 0, options: [.curveEaseInOut]) {
            for snap in snapshots {
                if let v = snap.layer.value(forKey: "targetFrame") as? NSValue {
                    snap.frame = v.cgRectValue
                }
                snap.transform = .identity
                snap.alpha = 1
            }
        } completion: { _ in
            // 落地小彈一下（可選）
            UIView.animate(withDuration: 0.08, delay: 0, options: [.curveEaseOut]) {
                snapshots.forEach { $0.transform = CGAffineTransform(scaleX: 1.03, y: 1.03) }
            } completion: { _ in
                UIView.animate(withDuration: 0.05, delay: 0, options: [.curveEaseIn]) {
                    snapshots.forEach { $0.transform = .identity }
                } completion: { _ in
                    snapshots.forEach { $0.removeFromSuperview() }
                    completion(hiddenPositions)
                }
            }
        }
    }
    private func animateFallsUsingOldCells(
        moves: [GameEngine.FallMove],
        completion: @escaping ([Pos]) -> Void
    ) {
        if moves.isEmpty { completion([]); return }

        boardView.layoutIfNeeded()

        var snapshots: [UIView] = []
        var hiddenPositions: [Pos] = []

        for m in moves {
            guard
                let fromFrame = boardView.frameInBoard(for: m.from),
                let toFrame   = boardView.frameInBoard(for: m.to)
            else { continue }

            let displayKind = m.tile.isSpecial ? currentSpecialDisplayKind : m.tile.kind
            let snap = makeTileSnapshot(kind: displayKind, frame: fromFrame, isSpecial: m.tile.isSpecial)
            snap.frame = fromFrame
            boardView.addSubview(snap)
            snapshots.append(snap)

            setCellsHidden(at: [m.from], hidden: true)
            hiddenPositions.append(m.from)
            setCellsHidden(at: [m.to], hidden: true)
            hiddenPositions.append(m.to)

            snap.layer.setValue(NSValue(cgRect: toFrame), forKey: "targetFrame")
        }

        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseInOut]) {
            for snap in snapshots {
                if let v = snap.layer.value(forKey: "targetFrame") as? NSValue {
                    snap.frame = v.cgRectValue
                }
            }
        } completion: { _ in
            snapshots.forEach { $0.removeFromSuperview() }
            completion(hiddenPositions)
        }
    }

    private func makeTileSnapshot(kind: TileKind, frame: CGRect, isSpecial: Bool = false) -> UIView {
        let size = CGSize(width: frame.width, height: frame.height)
        let tempCell = TileCell(frame: CGRect(origin: .zero, size: size))
        tempCell.configure(kind: kind, selected: false, isSpecial: isSpecial, artwork: engine.artwork(for: kind))
        tempCell.layoutIfNeeded()

        let snapshot = tempCell.contentView.snapshotView(afterScreenUpdates: true) ?? UIView(frame: CGRect(origin: .zero, size: size))
        snapshot.frame = frame
        return snapshot
    }
    private func unhideCells(at positions: [Pos]) {
        setCellsHidden(at: positions, hidden: false)
    }

    private func setCellsHidden(at positions: [Pos], hidden: Bool) {
        boardView.setTemporarilyHidden(positions, hidden: hidden)
    }

    deinit {
        specialCycleTimer?.invalidate()
        timeDisplayLink?.invalidate()
    }
    private func inDbg(_ msg: String) {
        guard debugInputFlow else { return }
        print("🧠[Input] \(msg)")
    }
    
    
    @objc private func handleTouchDown(_ gr: UILongPressGestureRecognizer) {
        let loc = gr.location(in: boardView)
        switch gr.state {
        case .began:
            let p = boardView.startPosition(at: loc) ?? boardView.nearestPosition(to: loc)
            touchDownStartPos = p
            isTouchDownLocked = (p != nil)
            print("🟨 TouchDown lock startPos=\(String(describing: p)) loc=\(loc)")
        case .ended, .cancelled, .failed:
            isTouchDownLocked = false
            touchDownStartPos = nil
        default:
            break
        }
    }
    private func clearSelectionUI() {
        selected = nil
        boardView.selected = nil
    }

    /// 尋找次數的標示：不限次數就不顯示；用完了按鈕變淡
    private func updateSearchBadge() {
        guard let left = engine.searchesLeft else {
            searchBadge?.isHidden = true
            searchButton?.alpha = 1
            return
        }
        searchBadge?.isHidden = false
        searchBadge?.text = " \(left) "
        searchButton?.alpha = left > 0 ? 1 : 0.4
    }

    @objc private func onSearchTap() {
        guard !isAnimating else { return }
        // 提示還亮著：不重複扣次數
        if let expires = hintExpiresAt, Date() < expires { return }
        guard engine.useSearch() else { return }   // 次數用完
        updateSearchBadge()
        hintTimer?.invalidate()
        hintExpiresAt = Date().addingTimeInterval(5.0)
        refreshHintsIfActive()
        hintTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: false) { [weak self] _ in
            self?.hintExpiresAt = nil
            self?.boardView.updateHintPositions([])
        }
    }

    private func showLevelIntroAndStart() {
        levelIntroTimer?.invalidate()
        levelIntroView?.removeFromSuperview()
        boardView.isUserInteractionEnabled = false

        // 典雅版：不模糊，只用半透明深色遮罩（跟動物轉轉一樣）
        let blur = UIVisualEffectView(effect: Palette.elegant ? nil : UIBlurEffect(style: .systemUltraThinMaterialDark))
        if Palette.elegant { blur.backgroundColor = UIColor.black.withAlphaComponent(0.45) }
        blur.alpha = Palette.elegant ? 1 : 0.8
        blur.translatesAutoresizingMaskIntoConstraints = false

        let card = UIView()
        card.backgroundColor = Palette.surface
        card.layer.cornerRadius = 20
        card.translatesAutoresizingMaskIntoConstraints = false

        let title = UILabel()
        title.text = "LEVEL \(engine.level)"
        title.font = UIFont.systemFont(ofSize: 26, weight: .bold)
        title.textColor = Palette.text
        title.textAlignment = .center

        let target = UILabel()
        target.text = "TARGET x \(engine.targetCount)"
        target.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        target.textColor = Palette.text
        target.textAlignment = .center

        let iconsRow = UIStackView()
        iconsRow.axis = .horizontal
        iconsRow.spacing = 10
        iconsRow.alignment = .center
        iconsRow.distribution = .equalSpacing

        for kind in TileKind.allCases {
            let icon = UIImageView(image: tileIcon(for: kind, size: 28))
            icon.tintColor = Palette.text
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 28),
                icon.heightAnchor.constraint(equalToConstant: 28),
            ])
            iconsRow.addArrangedSubview(icon)
        }

        let stack = UIStackView(arrangedSubviews: [title, target, iconsRow])
        stack.axis = .vertical
        stack.spacing = 12
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(blur)
        blur.contentView.addSubview(card)
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            blur.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            blur.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            blur.topAnchor.constraint(equalTo: view.topAnchor),
            blur.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            card.centerXAnchor.constraint(equalTo: blur.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: blur.centerYAnchor),
            card.widthAnchor.constraint(lessThanOrEqualTo: blur.widthAnchor, multiplier: 0.86),

            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),
        ])

        levelIntroView = blur

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleIntroTap(_:)))
        blur.addGestureRecognizer(tap)

        levelIntroTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            self?.startLevelAfterIntro()
        }
    }

    private func showLevelCompleteAndAdvance() {
        soundPlayer.playSuccess()
        boardView.isUserInteractionEnabled = false
        timeDisplayLink?.invalidate()
        timeEndDate = nil          // 換關期間不倒數，下一關開場後重新開始
        isTimerPaused = false
        pendingTimeOver = false

        // 動物拼拼版：用卡片顯示過關（不用描邊字）
        if Palette.elegant {
            showElegantLevelClear()
            return
        }

        let label = UILabel()
        let text = "Level Complete!"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 36, weight: .black),
            .foregroundColor: UIColor.black,
            .strokeColor: UIColor.systemYellow,
            .strokeWidth: -3
        ]
        label.attributedText = NSAttributedString(string: text, attributes: attributes)
        label.textAlignment = .center
        label.alpha = 0
        label.translatesAutoresizingMaskIntoConstraints = false

        let container = UIButton(type: .system)
        container.backgroundColor = .clear
        container.translatesAutoresizingMaskIntoConstraints = false
        container.addTarget(self, action: #selector(skipLevelCompleteOverlay), for: .touchUpInside)

        view.addSubview(container)
        container.addSubview(label)
        NSLayoutConstraint.activate([
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            container.topAnchor.constraint(equalTo: view.topAnchor),
            container.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])

        playConfetti()
        levelCompleteOverlay = container

        label.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
        UIView.animate(withDuration: 0.6, delay: 0, options: [.curveEaseOut]) {
            label.alpha = 1
            label.transform = CGAffineTransform(scaleX: 1.15, y: 1.15)
        } completion: { _ in
            UIView.animate(withDuration: 0.5, delay: 2.5, options: [.curveEaseIn]) {
                label.alpha = 0
                label.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
            } completion: { _ in
                label.removeFromSuperview()
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.advanceToNextLevel()
        }
    }

    /// 過關卡片：半透明遮罩＋圓角卡片（LEVEL N、Clear!、這關的 6 隻動物、點一下繼續），3 秒後自動進下一關
    private func showElegantLevelClear() {
        let container = UIButton(type: .custom)
        container.backgroundColor = UIColor.black.withAlphaComponent(0.28)
        container.alpha = 0
        container.translatesAutoresizingMaskIntoConstraints = false
        container.addTarget(self, action: #selector(skipLevelCompleteOverlay), for: .touchUpInside)

        let card = UIView()
        card.backgroundColor = Palette.surface
        card.layer.cornerRadius = 26
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = Palette.elegant ? 0 : 0.18   // 典雅版：不要陰影
        card.layer.shadowRadius = 24
        card.layer.shadowOffset = CGSize(width: 0, height: 12)
        card.isUserInteractionEnabled = false
        card.translatesAutoresizingMaskIntoConstraints = false

        let seal = UIImageView(image: UIImage(systemName: "checkmark.seal.fill"))
        seal.tintColor = Palette.accentPurple
        seal.contentMode = .scaleAspectFit
        seal.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            seal.widthAnchor.constraint(equalToConstant: 44),
            seal.heightAnchor.constraint(equalToConstant: 44),
        ])

        let caption = makeCaption("LEVEL \(engine.level)")
        caption.textAlignment = .center

        let title = UILabel()
        title.text = "Clear!"
        title.font = UIFont.systemFont(ofSize: 34, weight: .bold)
        title.textColor = Palette.text
        title.textAlignment = .center

        // 這一關的動物（跟計分卡一樣的小圖）
        let animals = UIStackView()
        animals.axis = .horizontal
        animals.spacing = 6
        for kind in TileKind.allCases {
            let icon = UIImageView(image: tileIcon(for: kind, size: 28))
            icon.tintColor = Palette.text
            icon.contentMode = .scaleAspectFit
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 28),
                icon.heightAnchor.constraint(equalToConstant: 28),
            ])
            animals.addArrangedSubview(icon)
        }

        let hint = UILabel()
        hint.text = "Tap to continue"
        hint.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        hint.textColor = Palette.secondaryText
        hint.textAlignment = .center

        let stack = UIStackView(arrangedSubviews: [seal, caption, title, animals, hint])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 10
        stack.setCustomSpacing(4, after: caption)
        stack.setCustomSpacing(18, after: title)
        stack.setCustomSpacing(18, after: animals)
        stack.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(container)
        container.addSubview(card)
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            container.topAnchor.constraint(equalTo: view.topAnchor),
            container.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            card.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 26),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -22),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 30),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -30),
        ])

        playConfetti()
        levelCompleteOverlay = container

        card.transform = CGAffineTransform(scaleX: 0.85, y: 0.85)
        UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.4) {
            container.alpha = 1
            card.transform = .identity
        }

        let level = engine.level
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            // 還在同一個過關畫面才自動往下（玩家可能已經點掉了）
            guard let self, levelCompleteOverlay === container, self.engine.level == level else { return }
            self.advanceToNextLevel()
        }
    }

    private func playConfetti() {
        let emitter = CAEmitterLayer()
        emitter.emitterPosition = CGPoint(x: view.bounds.midX, y: -20)
        emitter.emitterShape = .line
        emitter.emitterSize = CGSize(width: view.bounds.width, height: 1)

        let colors: [UIColor] = Palette.elegant
            ? [Palette.accentPurple, Palette.accentPink, Palette.primary,
               UIColor(red: 0.42, green: 0.55, blue: 0.75, alpha: 1), UIColor(red: 0.47, green: 0.63, blue: 0.50, alpha: 1)]
            : [.systemRed, .systemBlue, .systemGreen, .systemOrange, .systemYellow]
        let cells = colors.map { color -> CAEmitterCell in
            let cell = CAEmitterCell()
            cell.birthRate = 8
            cell.lifetime = 5.0
            cell.velocity = 200
            cell.velocityRange = 80
            cell.emissionLongitude = .pi
            cell.emissionRange = .pi / 4
            cell.spin = 3
            cell.spinRange = 4
            cell.scale = 0.04
            cell.scaleRange = 0.02
            cell.color = color.cgColor
            cell.contents = UIImage(systemName: "circle.fill")?.cgImage
            return cell
        }

        emitter.emitterCells = cells
        view.layer.addSublayer(emitter)

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            emitter.birthRate = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
            emitter.removeFromSuperlayer()
        }
    }

    @objc private func skipLevelCompleteOverlay() {
        advanceToNextLevel()
    }

    private func advanceToNextLevel() {
        guard let overlay = levelCompleteOverlay else { return }
        levelCompleteOverlay = nil
        overlay.removeFromSuperview()
        engine.startNewGame(level: engine.level + 1)
        titleLabel.text = "Level \(engine.level)"
        refreshHUD()
        boardView.reload()
        updateSpecialCycleState()
        showLevelIntroAndStart()
    }

    @objc private func handleIntroTap(_ gesture: UITapGestureRecognizer) {
        startLevelAfterIntro()
    }

    private func startLevelAfterIntro() {
        guard let blur = levelIntroView else { return }
        levelIntroTimer?.invalidate()
        levelIntroTimer = nil
        levelIntroView = nil
        UIView.animate(withDuration: 0.2, animations: {
            blur.alpha = 0
        }, completion: { _ in
            blur.removeFromSuperview()
        })
        startLevelTimer()
        boardView.isUserInteractionEnabled = true
    }

    private func refreshHintsIfActive() {
        guard let expiresAt = hintExpiresAt else { return }
        if Date() < expiresAt {
            let positions = engine.positionsForPotentialMatchSwaps()
            boardView.updateHintPositions(positions)
        } else {
            hintExpiresAt = nil
            boardView.updateHintPositions([])
        }
    }

    private func disableSystemBackGesture() {
        guard let nav = navigationController else { return }
        let gestures = nav.view.gestureRecognizers ?? []
        disabledPopGestures = gestures.filter { $0 is UIScreenEdgePanGestureRecognizer }
        disabledPopGestures.forEach { $0.isEnabled = false }
    }

    private func restoreSystemBackGesture() {
        disabledPopGestures.forEach { $0.isEnabled = true }
        disabledPopGestures.removeAll()
    }

    @objc private func handleBoardTap(_ gr: UITapGestureRecognizer) {
        let loc = gr.location(in: boardView)
        guard let p = boardView.startPosition(at: loc) ?? boardView.nearestPosition(to: loc) else { return }

        print("🟦 TAP pos=\(p) loc=\(loc)")

        // ✅ 你可以在這裡做兩件事：
        // 1) 如果沒選中任何格子：就選中這格（顯示 highlight）
        // 2) 如果已經選中一格：就把這格當成第二格（若相鄰就 swap）
        // 3) 如果點到 special cell：可以直接觸發 special（看你規則）

//        handleTapSelectionOrSpecial(at: p)
        boardViewDidTapCell(p)   // ✅ 走你原本的流程（special 才會爆）
    }
    

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        return true
    }

    // ✅ 只要開始滑，就別讓 tap 成功（避免點一下卻觸發交換）
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool {

        // tap 要等 pan 失敗才算成功（代表沒有滑）
        if gestureRecognizer === tapGR, otherGestureRecognizer === panGR {
            return true
        }
        return false
    }
}


private extension UILabel {
    func tracking(_ value: CGFloat) {
        guard let t = text else { return }
        let attr = NSMutableAttributedString(string: t)
        attr.addAttribute(.kern, value: value, range: NSRange(location: 0, length: attr.length))
        attributedText = attr
    }
}

private extension GameViewController {
    func refreshSpecialIfNeeded() {
        if needsSpecialRefresh {
            needsSpecialRefresh = false
            updateSpecialCycleState()
        }
    }

    private func pauseSpecialCycleForAnimation() {
        guard specialCycleTimer != nil else { return }
        needsSpecialRefresh = true
        specialCycleTimer?.invalidate()
        specialCycleTimer = nil
    }

    private func startLevelTimer() {
        // 不限時（簡單模式）：不倒數，時間條固定滿格（畫面上也藏起來）
        if engine.isUntimed {
            resumeTimeRemaining = nil
            timeRemaining = currentTimeLimit()
            timeEndDate = nil
            timeDisplayLink?.invalidate()
            timeDisplayLink = nil
            isTimerPaused = false
            pausedTimeRemaining = 0
            refreshHUD()
            return
        }
        // 從殘局繼續：用存下來的剩餘秒數（至少 1 秒、不超過這關上限）
        timeRemaining = resumeTimeRemaining.map { min(max($0, 1), currentTimeLimit()) } ?? currentTimeLimit()
        resumeTimeRemaining = nil
        pendingTimeOver = false
        timeEndDate = Date().addingTimeInterval(timeRemaining)
        timeDisplayLink?.invalidate()
        timeDisplayLink = CADisplayLink(target: self, selector: #selector(tickTimer))
        timeDisplayLink?.preferredFramesPerSecond = 60
        timeDisplayLink?.add(to: .main, forMode: .common)
        isTimerPaused = false
        pausedTimeRemaining = 0
        refreshHUD()
        // 開場畫面期間就有暫停原因（例如 App 在背景）：一開始就先停著
        if !timerHolds.isEmpty { pauseLevelTimerIfNeeded() }
    }

    private func pauseLevelTimerIfNeeded() {
        guard isTimerPaused == false else { return }
        guard let endDate = timeEndDate else { return }
        let remaining = max(0, endDate.timeIntervalSinceNow)
        pausedTimeRemaining = remaining
        timeRemaining = remaining
        timeEndDate = nil
        timeDisplayLink?.invalidate()
        isTimerPaused = true
        updateTimeProgress()
        updateTimeWarningState()
    }

    private func resumeLevelTimerIfNeeded() {
        guard isTimerPaused else { return }
        let remaining = pausedTimeRemaining
        pausedTimeRemaining = 0
        timeRemaining = remaining
        guard remaining > 0 else {
            isTimerPaused = false
            checkAndHandleLevelComplete()
            return
        }
        timeEndDate = Date().addingTimeInterval(remaining)
        timeDisplayLink?.invalidate()
        timeDisplayLink = CADisplayLink(target: self, selector: #selector(tickTimer))
        timeDisplayLink?.preferredFramesPerSecond = 60
        timeDisplayLink?.add(to: .main, forMode: .common)
        isTimerPaused = false
        updateTimeProgress()
        updateTimeWarningState()
    }

    @objc private func tickTimer() {
        guard let endDate = timeEndDate else { return }
        timeRemaining = max(0, endDate.timeIntervalSinceNow)
        updateTimeProgress()
        updateTimeWarningState()
        if timeRemaining <= 0 {
            timeDisplayLink?.invalidate()
            if isAnimating {
                pendingTimeOver = true
            } else {
                _ = checkAndHandleLevelComplete()
            }
        }
    }

    private func addTimeBonus() {
        guard timeRemaining > 0, !engine.isUntimed else { return }
        let limit = currentTimeLimit()
        let bonus = currentTimeBonus()
        // 倒數暫停中（例如消除動畫）：加在暫停的剩餘時間上，不要讓時鐘重新跑起來
        if isTimerPaused {
            pausedTimeRemaining = min(limit, pausedTimeRemaining + bonus)
            timeRemaining = pausedTimeRemaining
            refreshHUD()
            return
        }
        let remaining = max(0, timeEndDate?.timeIntervalSinceNow ?? timeRemaining)
        let newRemaining = min(limit, remaining + bonus)
        timeEndDate = Date().addingTimeInterval(newRemaining)
        timeRemaining = newRemaining
        refreshHUD()
    }

    private func isLevelActive() -> Bool {
        return timeRemaining > 0 && engine.hasMetTargets() == false
    }

    private func currentTimeLimit() -> Double {
        let limit = baseTimeLimit - Double(engine.level - 1)
        return max(10, limit)
    }

    private func currentTimeBonus() -> Double {
        let bonus = 2.0 - 0.05 * Double(engine.level - 1)
        return max(1.0, bonus)
    }

    private func updateTimeProgress() {
        let limit = currentTimeLimit()
        let ratio = min(max(timeRemaining / limit, 0), 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        progress.setProgress(Float(ratio), animated: false)
        CATransaction.commit()
    }

    private func updateTimeWarningState() {
        let shouldWarn = timeRemaining <= 5.0 && timeRemaining > 0
        if shouldWarn == timeWarningActive { return }
        timeWarningActive = shouldWarn
        if shouldWarn {
            progress.tintColor = Palette.progressWarning
            let pulse = CABasicAnimation(keyPath: "opacity")
            pulse.fromValue = 1.0
            pulse.toValue = 0.35
            pulse.duration = 0.4
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            progress.layer.add(pulse, forKey: "timePulse")
        } else {
            progress.tintColor = Palette.progress
            progress.layer.removeAnimation(forKey: "timePulse")
            progress.alpha = 1
        }
    }

    @discardableResult
    private func checkAndHandleLevelComplete() -> Bool {
        if engine.hasMetTargets() {
            showLevelCompleteAndAdvance()
            return true
        }
        if timeRemaining <= 0 || pendingTimeOver {
            pendingTimeOver = false
            timeDisplayLink?.invalidate()
            presentResult()
            return true
        }
        return false
    }
    // MARK: No-move alert + reshuffle

    private func presentNoMovesAlertAndReshuffle() {
        guard isShowingNoMovesAlert == false else { return }
        isShowingNoMovesAlert = true

        // 先鎖住操作，避免在 Alert 出來前又觸發交換
        boardView.isUserInteractionEnabled = false
        selected = nil
        boardView.selected = nil

        let alert = UIAlertController(
            title: "已沒有連線可能",
            message: "將重新洗牌",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "確定", style: .default) { [weak self] _ in
            guard let self else { return }
            self.isShowingNoMovesAlert = false
            self.performReshuffle()
        })

        present(alert, animated: true)
    }

    private func performReshuffle() {
        // 嘗試洗到「可玩」盤面；失敗就至少洗一次（避免卡死）
        let ok = engine.reshuffleUntilPlayable(maxTries: 800)
        if ok == false {
            _ = engine.reshuffleUntilPlayable(maxTries: 800)
        }

        // special 可能換位置，更新循環狀態
        updateSpecialCycleState()

        UIView.transition(with: boardView, duration: 0.25, options: [.transitionCrossDissolve]) {
            self.boardView.reloadAndLayout()
        } completion: { _ in
            self.boardView.isUserInteractionEnabled = true
        }
    }

}
//extension GameViewController: UIGestureRecognizerDelegate {
//    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
//                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
//        return true
//    }
//    @objc private func handleTouchDown(_ gr: UILongPressGestureRecognizer) {
//        let loc = gr.location(in: boardView)
//
//        switch gr.state {
//        case .began:
//            let p = boardView.startPosition(at: loc) ?? boardView.nearestPosition(to: loc)
//            touchDownStartPos = p
//            isTouchDownLocked = (p != nil)
////            print("🧠[TouchDown] lock startPos=\(String(describing: p)) loc=\(loc)")
//
//        case .ended, .cancelled, .failed:
//            isTouchDownLocked = false
//            touchDownStartPos = nil
//
//        default:
//            break
//        }
//    }
//
//}
    private var levelCompleteOverlay: UIView?

// MARK: - 打發時間平台
extension GameViewController {
    /// 平台詢問「返回目錄？」時：暫停關卡倒數
    func hostPause() {
        setTimerHold(true, .host)
    }

    /// 玩家選「繼續玩」：恢復倒數（只恢復平台自己暫停的那一次）
    func hostResume() {
        setTimerHold(false, .host)
    }

    /// 離開這一局：把所有計時器停掉，才不會人已經離開了還在倒數、跳出 Game Over
    func hostTearDown() {
        saveProgressIfNeeded()   // 要先存，下面會把計時器清掉
        timerHolds = []
        timeDisplayLink?.invalidate()
        timeDisplayLink = nil
        timeEndDate = nil
        specialCycleTimer?.invalidate()
        specialCycleTimer = nil
        swipeTimer?.invalidate()
        swipeTimer = nil
        levelIntroTimer?.invalidate()
        levelIntroTimer = nil
        hintTimer?.invalidate()
        hintTimer = nil
    }
}

// MARK: - 殘局存檔（嵌入動物拼拼時）
extension GameViewController {
    /// 存下目前的盤面與這一關剩下的秒數；這局已經結束就不存
    func saveProgressIfNeeded() {
        guard isEmbedded, !isFinished else { return }
        let remaining: Double
        if let endDate = timeEndDate {
            remaining = endDate.timeIntervalSinceNow
        } else if isTimerPaused {
            remaining = pausedTimeRemaining
        } else if levelIntroView != nil {
            remaining = resumeTimeRemaining ?? currentTimeLimit()   // 關卡開場畫面：還沒開始倒數
        } else {
            remaining = timeRemaining
        }
        // 過關畫面（已達標）：還原時直接進下一關；時間已經用完：沒有殘局
        guard remaining > 0.5 || engine.hasMetTargets() else {
            Match3SaveStore.clear()
            return
        }
        Match3SaveStore.save(Match3SavedGame(engine: engine.snapshot(), timeRemaining: max(remaining, 0)))
    }
}
