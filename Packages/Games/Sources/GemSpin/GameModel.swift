import SwiftUI
import UIKit

struct Hex: Hashable, Identifiable {
    let q: Int
    let r: Int
    var id: String { "\(q),\(r)" }
    var ring: Int { max(abs(q), abs(r), abs(-q-r)) }

    static let directions = [
        Hex(q: 1, r: 0), Hex(q: 1, r: -1), Hex(q: 0, r: -1),
        Hex(q: -1, r: 0), Hex(q: -1, r: 1), Hex(q: 0, r: 1)
    ]

    static func + (lhs: Hex, rhs: Hex) -> Hex {
        Hex(q: lhs.q + rhs.q, r: lhs.r + rhs.r)
    }
}

struct MazeConnection: Hashable {
    let firstSide: Int
    let secondSide: Int

    init(firstSide: Int, secondSide: Int) {
        self.firstSide = min(firstSide, secondSide)
        self.secondSide = max(firstSide, secondSide)
    }
}

struct MazeBallSegment: Equatable {
    let cell: Hex
    let connection: MazeConnection
    let fromSide: Int
}

private struct MazeEndpoint: Hashable {
    let cell: Hex
    let side: Int
}

enum OrbColor: Int, CaseIterable {
    case red, blue, yellow, forest, orange, purple, mint, pink, lightBlue, brown
    // 後 5 種只在嵌入動物拼拼（15 隻動物）時用到；打發時間版最多用前 10 種
    case teal, lime, coral, indigo, gray

    var color: Color {
        if GemSpinStyle.elegant, rawValue < GemSpinStyle.elegantOrbColors.count {
            return GemSpinStyle.elegantOrbColors[rawValue]
        }
        return classicColor
    }

    private var classicColor: Color {
        switch self {
        case .red: .red
        case .blue: Color(red: 0.17, green: 0.48, blue: 1)
        case .yellow: Color(red: 1, green: 0.82, blue: 0.16)
        case .forest: Color(red: 0.05, green: 0.48, blue: 0.28)
        case .orange: .orange
        case .purple: Color(red: 0.58, green: 0.28, blue: 0.95)
        case .mint: Color(red: 0.34, green: 0.92, blue: 0.63)
        case .pink: Color(red: 1, green: 0.38, blue: 0.68)
        case .lightBlue: Color(red: 0.35, green: 0.82, blue: 1)
        case .brown: Color(red: 0.48, green: 0.27, blue: 0.12)
        case .teal: Color(red: 0.0, green: 0.62, blue: 0.62)
        case .lime: Color(red: 0.72, green: 0.86, blue: 0.18)
        case .coral: Color(red: 1, green: 0.5, blue: 0.42)
        case .indigo: Color(red: 0.32, green: 0.3, blue: 0.78)
        case .gray: Color(red: 0.62, green: 0.64, blue: 0.7)
        }
    }

    var name: String {
        ["紅", "藍", "黃", "深綠", "橘", "紫", "淺綠", "粉紅", "淺藍", "咖啡",
         "藍綠", "萊姆", "珊瑚", "靛藍", "灰"][rawValue]
    }
}

enum GameMode {
    case singleRing
    case alternatingRings
    case sevenHex
    case autoMaze
    case risingGems
    case fourColor

    var isMaze: Bool { self == .sevenHex || self == .autoMaze }
}

@MainActor
final class GameModel: ObservableObject {
    @Published var level = 1
    @Published var score = 0
    @Published private(set) var remainingTime: Double = 30
    @Published var isGameOver = false
    @Published private(set) var isShowingMainMenu = true
    @Published private(set) var gameMode: GameMode = .singleRing
    @Published var selectedRing = 1
    @Published private(set) var selectedRingScale: CGFloat = 1.1
    @Published private(set) var collectedByColor: [OrbColor: Int] = [:]
    @Published var orbs: [Hex: OrbColor] = [:]
    @Published var matches: Set<Hex> = []
    @Published private(set) var disappearingCells: Set<Hex> = []
    @Published private(set) var appearingCells: Set<Hex> = []
    @Published var comboMessage = "轉動圓環，連成 3 顆同色珠"
    @Published private(set) var comboCount = 0
    @Published private(set) var dragOffsetSteps: CGFloat = 0
    @Published private(set) var isRotating = false
    @Published private(set) var isInteractiveDragging = false
    @Published private(set) var isResolving = false
    @Published private(set) var entranceHex = Hex(q: 0, r: -2)
    @Published private(set) var entranceAnchor = Hex(q: 0, r: -1)
    @Published private(set) var exitHex = Hex(q: 0, r: 2)
    @Published private(set) var exitAnchor = Hex(q: 0, r: 1)
    @Published private(set) var mazeConnections: [Hex: [MazeConnection]] = [:]
    @Published private(set) var solvedMazeConnections: [Hex: Set<MazeConnection>] = [:]
    @Published private(set) var isMazeSolved = false
    @Published private(set) var mazeSolutionCellCount = 3
    @Published private(set) var mazeLevel = 1
    @Published private(set) var mazeBoardCells: [Hex] = [Hex(q: 0, r: 0)] + Hex.directions
    @Published private(set) var mazeDiskCenters: [Hex] = [Hex(q: 0, r: 0)]
    @Published private(set) var mazeConnectorCount = 0
    @Published private(set) var activeMazeDisk = 0
    @Published private(set) var ballCell = Hex(q: 0, r: 0)
    @Published private(set) var ballIncomingSide: Int?
    @Published private(set) var ballSegment: MazeBallSegment?
    @Published private(set) var ballProgress: CGFloat = 0
    @Published private(set) var isBallMoving = false
    @Published private(set) var isBallPaused = false
    @Published var hasBallReachedGoal = false
    private var plannedMazePath: [Hex] = []
    private var autoRotationTask: Task<Void, Never>?
    private var ballMovementTask: Task<Void, Never>?
    private var isRingChangePending = false
    private var countdownTask: Task<Void, Never>?
    /// 打發時間平台詢問「返回目錄？」時暫停倒數
    var isHostPaused = false
    /// App 不在前景（進背景、拉下控制中心、切換 App）：暫停倒數
    var isAppInactive = false
    /// 新手教學說明頁開著：暫停倒數
    var isHelpOpen = false
    /// 右上角「？」按下時呼叫（外層有給說明頁才會設定）
    var onHelpRequest: (() -> Void)?
    /// 嵌入其他 App（動物拼拼）時才會設定：
    /// - onExitRequest：「返回」直接離開這款遊戲（模式在外層選，不回模式選單）
    /// - onGameOver：時間到、一局結束時回報模式與總分（排行榜用）
    var onExitRequest: (() -> Void)?
    var onGameOver: ((GameMode, Int) -> Void)?
    var isEmbedded: Bool { onExitRequest != nil }
    /// 嵌入時左上角改成外層 App 樣式的按鈕（例如「☰ 主畫面」）
    var homeButtonTitle: String?
    /// 最高分（外層 App 給的排行榜成績），畫面上顯示這個跟目前分數較高的那個
    var highScore = 0
    /// 畫面上方的遊戲名稱（嵌入時可換，例如「動物轉轉」）
    var displayTitle = "寶石旋轉"
    /// 不限時（簡單模式）：沒有倒數、不會時間到，只要過關就一直往下玩
    var isUntimed = false
    /// 嵌入時的殘局存檔 key（nil：不存，打發時間平台維持原樣）
    var saveKey: String?
    private var gameSessionID = UUID()

    // The seven-hex mode is a center tile surrounded by one rotatable ring.
    /// 可轉動的圈數（不含中心）：打發時間 5 圈；動物拼拼 4 圈（盤面少一圈，每格自動變大）
    var ringSetting = 5
    var ringCount: Int { gameMode.isMaze ? 1 : ringSetting }

    /// 嵌入動物拼拼時：每種珠子上畫一隻動物
    var artworkImages: [UIImage] = []
    var usesArtwork: Bool { !artworkImages.isEmpty }
    /// 這一局動物的出場順序（artworkImages 的 index），每局開新局時重新洗牌
    private(set) var artworkOrder: [Int] = []
    /// 動物版：一開始幾種動物、每過幾關多一種（最多 artworkImages 的張數、15 種）
    var artworkStartCount = 10
    var artworkLevelsPerExtra = 3
    /// 幾顆相連就消除（預設 3）
    var minimumMatch = 3
    /// 消除後補上的珠子，不會跟旁邊同色的連在一起（動物拼拼版；打發時間維持原本的連鎖）
    var refillAvoidsMatches = false
    /// 過關時先顯示過關卡片（動物拼拼版）；打發時間維持原本直接進下一關
    var showsLevelClear = false
    /// 正在顯示過關卡片的關卡（nil：沒有顯示）
    @Published private(set) var levelClearShown: Int?
    /// 新的一關開始時先顯示關卡任務卡片（動物拼拼版，跟動物消消一樣）
    var showsLevelIntro = false
    /// 正在顯示關卡任務的關卡（nil：沒有顯示）；顯示時不倒數、不能操作
    @Published private(set) var levelIntroShown: Int?

    private func beginLevelIntro() {
        let shownLevel = level
        let session = gameSessionID
        levelIntroShown = shownLevel
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, self.gameSessionID == session, self.levelIntroShown == shownLevel else { return }
            self.dismissLevelIntro()
        }
    }

    /// 關掉關卡任務卡片，開始倒數（2 秒到或玩家點一下）
    func dismissLevelIntro() {
        guard levelIntroShown != nil else { return }
        levelIntroShown = nil
        startCountdown()
    }

    /// 棋盤下方顯示「隨機」按鈕（動物拼拼版）
    var showsShuffle = false
    /// 「隨機」一局可以用幾次（nil = 不限）。換關不會重置，開新局才重置
    var shuffleLimit: Int?
    @Published private(set) var shufflesLeft: Int?
    /// 現在可以按「隨機」（不在轉動、消除、過關卡片中，而且還有次數）
    var canShuffle: Bool {
        !isResolving && !isRotating && !isInteractiveDragging && !isGameOver
            && levelClearShown == nil && levelIntroShown == nil && !isShowingMainMenu && !gameMode.isMaze
            && (shufflesLeft ?? 1) > 0
    }

    /// 「隨機」：把場上的動物全部重新隨機排一次，相鄰的格子不會是同一種。
    /// 收集數、分數、輪到的圈都不變；動畫進行中倒數暫停（isResolving）
    func shuffleBoard() {
        guard canShuffle else { return }
        if let left = shufflesLeft { shufflesLeft = left - 1 }
        isResolving = true
        matches = []
        let session = gameSessionID
        let all = Set(cells)
        Task { @MainActor [weak self] in
            guard let self else { return }
            withAnimation(.easeIn(duration: 0.25)) { self.disappearingCells = all }
            try? await Task.sleep(for: .milliseconds(250))
            guard self.gameSessionID == session, !self.isGameOver else { return }

            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                self.disappearingCells = []
                self.appearingCells = all
                self.orbs = self.makeBoardWithoutAdjacentSameColor()
            }
            withAnimation(.easeOut(duration: 0.3)) { self.appearingCells = [] }
            try? await Task.sleep(for: .milliseconds(300))
            guard self.gameSessionID == session, !self.isGameOver else { return }

            self.isResolving = false
            self.comboMessage = self.gameMode == .alternatingRings ? "轉動最外圈" : "輪到第 \(self.selectedRing) 圈"
            self.saveProgress()
        }
    }

    /// 重新排一盤：每一格都跟周圍 6 格不同種（10 種動物一定排得出來；排不出來就退回不會直接消除的排法）
    private func makeBoardWithoutAdjacentSameColor() -> [Hex: OrbColor] {
        let cellSet = Set(cells)
        for _ in 0..<50 {
            var board: [Hex: OrbColor] = [:]
            var failed = false
            for cell in cells.shuffled() {
                let used = Set(Hex.directions.map { cell + $0 }.filter(cellSet.contains).compactMap { board[$0] })
                guard let color = activeColors.filter({ !used.contains($0) }).randomElement() else {
                    failed = true
                    break
                }
                board[cell] = color
            }
            if !failed { return board }
        }
        return makeBoardWithoutMatches()
    }

    func artwork(for orb: OrbColor) -> UIImage? {
        guard orb.rawValue < artworkOrder.count else { return nil }
        let index = artworkOrder[orb.rawValue]
        return index < artworkImages.count ? artworkImages[index] : nil
    }

    /// 新的一局：重新洗牌，決定這局出場的動物與加入順序
    private func shuffleArtwork() {
        artworkOrder = usesArtwork ? Array(artworkImages.indices).shuffled() : []
    }

    var activeColors: [OrbColor] {
        if usesArtwork {
            let maxCount = min(artworkImages.count, OrbColor.allCases.count)
            let count = artworkStartCount + (level - 1) / max(1, artworkLevelsPerExtra)
            return Array(OrbColor.allCases.prefix(min(max(count, 1), maxCount)))
        }
        let count = level >= 10 ? 10 : (level >= 5 ? 9 : 8)
        return Array(OrbColor.allCases.prefix(count))
    }
    var colorCount: Int { activeColors.count }
    /// 每種要收集幾顆才過關：第 1 關 collectionBase，之後每關 + collectionStep
    /// （打發時間 10、+2；動物拼拼由外層設定）
    var collectionBase = 10
    var collectionStep = 2
    var collectionTarget: Int { collectionBase + (level - 1) * collectionStep }
    var levelTimeLimit: Double { Double(max(1, 31 - level)) }
    var timeProgress: Double { min(max(remainingTime / levelTimeLimit, 0), 1) }
    var cells: [Hex] {
        gameMode.isMaze
            ? mazeBoardCells
            : (0...ringCount).flatMap(Self.cells(on:))
    }
    var mazeTracks: [[Hex]] {
        mazeDiskCenters.map { Self.cells(on: 1, around: $0) }
    }
    var mazeDiskCellSets: [Set<Hex>] {
        mazeDiskCenters.map { center in
            Set(Self.cells(on: 0, around: center) + Self.cells(on: 1, around: center))
        }
    }

    init() {
        startLevel(shouldStartCountdown: false)
    }

    func startLevel(shouldStartCountdown: Bool = true) {
        autoRotationTask?.cancel()
        ballMovementTask?.cancel()
        gameSessionID = UUID()
        isGameOver = false
        isRingChangePending = false
        if gameMode == .risingGems || gameMode == .fourColor {
            countdownTask?.cancel()
            return
        }
        switch gameMode {
        case .risingGems, .fourColor:
            break
        case .singleRing:
            selectedRing = Int.random(in: 1...ringCount)
        case .alternatingRings:
            selectedRing = ringCount
        case .sevenHex, .autoMaze:
            selectedRing = 1
            configureMazeBoard()
            randomizeMazePortals()
        }
        selectedRingScale = 1.1
        collectedByColor = Dictionary(uniqueKeysWithValues: activeColors.map { ($0, 0) })
        orbs = makeBoardWithoutMatches()
        mazeConnections = gameMode.isMaze ? makeScrambledMaze() : [:]
        solvedMazeConnections = [:]
        isMazeSolved = false
        matches = findMatches()
        comboMessage = gameMode.isMaze
            ? (gameMode == .autoMaze ? "觸碰螢幕，控制球沿線前進" : "拖曳旋轉外圍六角形")
            : (gameMode == .alternatingRings ? "轉動最外圈" : "輪到第 \(selectedRing) 圈")
        comboCount = 0
        levelIntroShown = nil
        if shouldStartCountdown, !gameMode.isMaze, showsLevelIntro {
            // 動物拼拼版：先顯示關卡任務（跟動物消消一樣），2 秒後或點一下才開始倒數
            countdownTask?.cancel()
            remainingTime = levelTimeLimit
            beginLevelIntro()
        } else if shouldStartCountdown, !gameMode.isMaze {
            startCountdown()
        } else {
            remainingTime = levelTimeLimit
        }
        resetMazeBall()
        if gameMode == .autoMaze {
            startAutoRotation()
        }
    }

    func startGame(mode: GameMode) {
        gameMode = mode
        isShowingMainMenu = false
        restartGame()
    }

    func restartGame() {
        countdownTask?.cancel()
        autoRotationTask?.cancel()
        ballMovementTask?.cancel()
        gameSessionID = UUID()
        level = 1
        levelClearShown = nil
        shuffleArtwork()   // 動物版：每局換一批動物
        shufflesLeft = shuffleLimit   // 新的一局才重置隨機次數（換關不重置）
        score = 0
        matches = []
        disappearingCells = []
        appearingCells = []
        isRotating = false
        isInteractiveDragging = false
        isResolving = false
        isRingChangePending = false
        isShowingMainMenu = false
        startLevel()
    }

    func returnToMainMenu() {
        countdownTask?.cancel()
        autoRotationTask?.cancel()
        ballMovementTask?.cancel()
        gameSessionID = UUID()
        isGameOver = false
        isShowingMainMenu = true
        isRotating = false
        isInteractiveDragging = false
        isResolving = false
        isRingChangePending = false
        matches = []
        disappearingCells = []
        appearingCells = []
    }

    /// 畫面上的「返回」：嵌入時離開遊戲，否則回模式選單
    func leave() {
        guard let onExitRequest else {
            returnToMainMenu()
            return
        }
        saveProgress()
        stopAllTasks()
        onExitRequest()
    }

    // MARK: - 殘局存檔（嵌入動物拼拼時）

    /// 存下目前這一局；還在模式選單、已經結束（時間到）就不存
    func saveProgress() {
        guard let saveKey, !isShowingMainMenu, !isGameOver, remainingTime > 0 else { return }
        let saved = GemSpinSavedGame(
            level: level,
            score: score,
            remainingTime: remainingTime,
            selectedRing: selectedRing,
            collected: Dictionary(uniqueKeysWithValues: collectedByColor.map { ($0.key.rawValue, $0.value) }),
            orbs: orbs.map { [$0.key.q, $0.key.r, $0.value.rawValue] },
            artworkOrder: artworkOrder,
            shufflesLeft: shufflesLeft
        )
        GemSpinSaveStore.save(saved, key: saveKey)
    }

    func clearSavedProgress() {
        if let saveKey { GemSpinSaveStore.clear(key: saveKey) }
    }

    /// 從殘局繼續；存檔跟盤面對不起來（壞掉）就開新局
    func restore(_ saved: GemSpinSavedGame, mode: GameMode) {
        stopAllTasks()
        levelClearShown = nil
        levelIntroShown = nil
        gameMode = mode
        isShowingMainMenu = false
        isGameOver = false
        isRotating = false
        isInteractiveDragging = false
        isResolving = false
        isRingChangePending = false
        level = max(1, saved.level)
        score = max(0, saved.score)
        // 隨機次數：有限制時用存檔裡剩下的（沒有就給滿），不限次數就維持不限
        shufflesLeft = shuffleLimit.map { limit in min(max(saved.shufflesLeft ?? limit, 0), limit) }
        // 動物順序：用存檔裡的；沒有或對不上就重新洗牌
        if let order = saved.artworkOrder, order.sorted() == Array(artworkImages.indices) {
            artworkOrder = order
        } else {
            shuffleArtwork()
        }

        var restored: [Hex: OrbColor] = [:]
        for item in saved.orbs where item.count == 3 {
            if let color = OrbColor(rawValue: item[2]) { restored[Hex(q: item[0], r: item[1])] = color }
        }
        // 盤面格子對不上（例如圈數改了）或用到這關還沒出場的動物：開新局
        let allowed = Set(activeColors)
        guard Set(restored.keys) == Set(cells), restored.values.allSatisfy({ allowed.contains($0) }) else {
            restartGame()
            return
        }

        selectedRing = min(max(saved.selectedRing, 1), ringCount)
        selectedRingScale = 1.1
        var collected = Dictionary(uniqueKeysWithValues: activeColors.map { ($0, 0) })
        for (raw, count) in saved.collected {
            if let color = OrbColor(rawValue: raw), collected[color] != nil { collected[color] = count }
        }
        collectedByColor = collected
        orbs = restored
        matches = []
        disappearingCells = []
        appearingCells = []
        mazeConnections = [:]
        solvedMazeConnections = [:]
        isMazeSolved = false
        comboCount = 0
        comboMessage = gameMode == .alternatingRings ? "轉動最外圈" : "輪到第 \(selectedRing) 圈"
        resetMazeBall()

        if hasCompletedLevel {   // 存檔時剛好過關：直接下一關
            level += 1
            startLevel()
            return
        }
        startCountdown(from: saved.remainingTime)
        matches = findMatches()
        if !matches.isEmpty { beginAutomaticResolution() }
    }

    /// 停掉倒數與所有背景工作（離開遊戲時用）
    func stopAllTasks() {
        countdownTask?.cancel()
        autoRotationTask?.cancel()
        ballMovementTask?.cancel()
        gameSessionID = UUID()
    }

    func refreshMaze() {
        guard gameMode.isMaze else { return }
        isRotating = false
        isInteractiveDragging = false
        isResolving = false
        dragOffsetSteps = 0
        startLevel(shouldStartCountdown: false)
    }

    func setMazeLevel(_ newLevel: Int) {
        guard gameMode.isMaze, (1...2).contains(newLevel), mazeLevel != newLevel else { return }
        mazeLevel = newLevel
        refreshMaze()
    }

    func restartMazeBall() {
        guard gameMode == .autoMaze else { return }
        resetMazeBall()
        comboMessage = "觸碰螢幕，控制球沿線前進"
    }

    func mazeTrack(containing cell: Hex) -> [Hex]? {
        mazeTracks.first { $0.contains(cell) }
    }

    func mazeRotationCenter(for disk: Int) -> Hex {
        mazeDiskCenters.indices.contains(disk) ? mazeDiskCenters[disk] : Hex(q: 0, r: 0)
    }

    func rotateSelected(clockwise: Bool) {
        guard !isRotating, !isGameOver else { return }
        let rotatingRing = selectedRing
        isRotating = true
        dragOffsetSteps = 0

        withAnimation(.easeInOut(duration: 0.28)) {
            dragOffsetSteps = clockwise ? 1 : -1
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            guard !isGameOver else { return }
            rotate(ring: rotatingRing, steps: clockwise ? 1 : -1)
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                dragOffsetSteps = 0
                isRotating = false
            }
            finishRotation()
        }
    }

    func updateInteractiveDrag(steps: CGFloat) {
        guard !isResolving else { return }
        if !isRotating {
            return
        } else if !isInteractiveDragging {
            return
        }
        let trackCount = gameMode.isMaze
            ? (mazeTracks.indices.contains(activeMazeDisk) ? mazeTracks[activeMazeDisk].count : 6)
            : Self.cells(on: selectedRing).count
        let limit = CGFloat(trackCount) / 2
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            dragOffsetSteps = min(max(steps, -limit), limit)
        }
    }

    func beginInteractiveDrag(mazeDisk: Int = 0) {
        guard !isRotating, !isResolving, !isGameOver else { return }
        if gameMode.isMaze {
            activeMazeDisk = min(max(mazeDisk, 0), max(mazeTracks.count - 1, 0))
        }
        isRotating = true
        isInteractiveDragging = true
        dragOffsetSteps = 0
        comboCount = 0
    }

    func endInteractiveDrag() {
        guard isInteractiveDragging else { return }
        isInteractiveDragging = false
        let rotatingRing = selectedRing
        let snappedSteps = Int(dragOffsetSteps.rounded())
        withAnimation(.easeOut(duration: 0.18)) {
            dragOffsetSteps = CGFloat(snappedSteps)
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            guard !isGameOver else { return }
            if snappedSteps != 0 {
                if gameMode.isMaze {
                    rotateMazeTrack(disk: activeMazeDisk, steps: snappedSteps)
                    updateMazeSolution()
                } else {
                    rotate(ring: rotatingRing, steps: snappedSteps)
                }
            }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                dragOffsetSteps = 0
                isRotating = false
            }
            if snappedSteps != 0 {
                finishRotation()
            } else {
                beginAutomaticResolution()
            }
        }
    }

    func rotate(ring: Int, steps: Int) {
        guard ring == selectedRing, !isGameOver else { return }
        if gameMode.isMaze {
            rotateMazeTrack(disk: activeMazeDisk, steps: steps)
        } else if gameMode == .alternatingRings {
            for currentRing in 1...ringCount {
                let direction = currentRing.isMultiple(of: 2) ? -1 : 1
                rotateTrack(ring: currentRing, steps: steps * direction)
            }
        } else {
            rotateTrack(ring: ring, steps: steps)
        }
        matches = findMatches()
        if gameMode.isMaze {
            updateMazeSolution()
            comboMessage = isMazeSolved ? "迷宮連線完成！" : "旋轉外圈，連接 START 與 GOAL"
        } else {
            comboMessage = matches.isEmpty ? "再轉一步，尋找同色連線" : "發現 \(matches.count) 顆連線！"
        }
    }

    func animatedDragOffset(for ring: Int) -> CGFloat {
        guard isRotating else { return 0 }
        if gameMode == .alternatingRings {
            guard ring > 0 else { return 0 }
            return ring.isMultiple(of: 2) ? -dragOffsetSteps : dragOffsetSteps
        }
        return ring == selectedRing ? dragOffsetSteps : 0
    }

    func animatedMazeDragOffset(for cell: Hex) -> CGFloat {
        guard isRotating,
              mazeTracks.indices.contains(activeMazeDisk),
              mazeTracks[activeMazeDisk].contains(cell) else { return 0 }
        return dragOffsetSteps
    }

    private func rotateTrack(ring: Int, steps: Int) {
        let track = Self.cells(on: ring)
        guard !track.isEmpty else { return }
        let old = track.compactMap { orbs[$0] }
        let oldMazeConnections = track.map { mazeConnections[$0] ?? [] }
        for index in track.indices {
            let sourceIndex = (index - steps % old.count + old.count) % old.count
            orbs[track[index]] = old[sourceIndex]
            if gameMode.isMaze {
                mazeConnections[track[index]] = oldMazeConnections[sourceIndex]
            }
        }
    }

    private func rotateMazeTrack(disk: Int, steps: Int) {
        guard mazeTracks.indices.contains(disk) else { return }
        let track = mazeTracks[disk]
        let oldMazeConnections = track.map { mazeConnections[$0] ?? [] }
        for index in track.indices {
            let sourceIndex = (index - steps % track.count + track.count) % track.count
            mazeConnections[track[index]] = oldMazeConnections[sourceIndex]
        }
    }

    private func isMazeDiskPaused(_ disk: Int) -> Bool {
        guard isBallMoving, mazeDiskCellSets.indices.contains(disk) else { return false }
        let occupiedCell = ballSegment?.cell ?? ballCell
        if isBallPaused {
            return mazeTracks.indices.contains(disk)
                && mazeTracks[disk].contains(occupiedCell)
        }
        return mazeDiskCellSets[disk].contains(occupiedCell)
    }

    private func resetMazeBall() {
        ballMovementTask?.cancel()
        ballCell = entranceHex
        ballIncomingSide = nil
        ballSegment = nil
        ballProgress = 0
        isBallMoving = false
        isBallPaused = false
        hasBallReachedGoal = false
    }

    func moveMazeBall() {
        guard gameMode == .autoMaze, !hasBallReachedGoal else { return }
        if isBallMoving {
            isBallPaused.toggle()
            comboMessage = isBallPaused ? "小球已暫停，再按一下繼續" : "小球繼續前進"
            return
        }
        isBallMoving = true
        isBallPaused = false
        ballMovementTask = Task { @MainActor [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                while self.isBallPaused, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(30))
                }
                guard !Task.isCancelled else { return }
                let currentCell: Hex
                let incomingSide: Int
                if self.ballCell == self.entranceHex {
                    currentCell = self.entranceAnchor
                    incomingSide = Self.side(from: self.entranceAnchor, to: self.entranceHex)
                } else {
                    guard let side = self.ballIncomingSide else {
                        self.isBallMoving = false
                        self.comboMessage = "前方沒有路，球卡住了"
                        return
                    }
                    currentCell = self.ballCell
                    incomingSide = side
                }

                guard let connection = self.mazeConnections[currentCell]?.first(where: {
                    $0.firstSide == incomingSide || $0.secondSide == incomingSide
                }) else {
                    self.isBallMoving = false
                    self.comboMessage = self.ballCell == self.entranceHex
                        ? "START 尚未接通，等待轉盤"
                        : "前方路線未接通，球卡住了"
                    return
                }

                let outgoingSide = connection.firstSide == incomingSide
                    ? connection.secondSide
                    : connection.firstSide
                self.ballCell = currentCell
                self.ballIncomingSide = incomingSide
                self.ballSegment = MazeBallSegment(
                    cell: currentCell,
                    connection: connection,
                    fromSide: incomingSide
                )
                self.ballProgress = 0

                for frame in 1...30 {
                    try? await Task.sleep(for: .milliseconds(20))
                    guard !Task.isCancelled else { return }
                    while self.isBallPaused, !Task.isCancelled {
                        try? await Task.sleep(for: .milliseconds(30))
                    }
                    guard !Task.isCancelled else { return }
                    self.ballProgress = CGFloat(frame) / 30
                }
                self.ballSegment = nil
                self.ballProgress = 0

                if currentCell == self.exitAnchor,
                   outgoingSide == Self.side(from: self.exitAnchor, to: self.exitHex) {
                    self.ballCell = self.exitHex
                    self.ballIncomingSide = nil
                    self.isBallMoving = false
                    self.isBallPaused = false
                    self.hasBallReachedGoal = true
                    self.comboMessage = "抵達 GOAL！"
                    self.autoRotationTask?.cancel()
                    return
                }

                let neighbor = Self.neighbor(of: currentCell, across: outgoingSide)
                guard self.mazeConnections[neighbor] != nil else {
                    self.isBallMoving = false
                    self.isBallPaused = false
                    self.comboMessage = "前方沒有區塊，返回 START"
                    self.restartMazeBall()
                    return
                }
                self.ballCell = neighbor
                self.ballIncomingSide = (outgoingSide + 3) % 6
            }
        }
    }

    private func startAutoRotation() {
        autoRotationTask?.cancel()
        autoRotationTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.gameMode == .autoMaze {
                try? await Task.sleep(for: .milliseconds(1_400))
                guard !Task.isCancelled else { return }

                for disk in self.mazeTracks.indices {
                    guard !Task.isCancelled else { return }
                    if self.isMazeDiskPaused(disk) { continue }
                    self.activeMazeDisk = disk
                    self.isRotating = true
                    self.dragOffsetSteps = 0
                    withAnimation(.linear(duration: 0.65)) {
                        self.dragOffsetSteps = 1
                    }
                    try? await Task.sleep(for: .milliseconds(650))
                    guard !Task.isCancelled else { return }
                    self.rotateMazeTrack(disk: disk, steps: 1)
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        self.dragOffsetSteps = 0
                        self.isRotating = false
                    }
                }
            }
        }
    }

    private func randomOrb() -> OrbColor {
        activeColors.randomElement() ?? .red
    }

    private func configureMazeBoard() {
        activeMazeDisk = 0
        if mazeLevel == 1 {
            mazeDiskCenters = [Hex(q: 0, r: 0)]
            mazeConnectorCount = 0
            mazeBoardCells = Self.cells(on: 0) + Self.cells(on: 1)
        } else {
            let left = Hex(q: -2, r: 0)
            let right = Hex(q: 2, r: -1)
            mazeDiskCenters = [left, right]
            mazeConnectorCount = Int.random(in: 1...2)
            let connectors = [Hex(q: 0, r: -1), Hex(q: 0, r: 0)]
                .shuffled()
                .prefix(mazeConnectorCount)
            let disks = mazeDiskCenters.flatMap {
                Self.cells(on: 0, around: $0) + Self.cells(on: 1, around: $0)
            }
            mazeBoardCells = Array(Set(disks + connectors)).sorted {
                $0.r == $1.r ? $0.q < $1.q : $0.r < $1.r
            }
        }
    }

    private func randomizeMazePortals() {
        if mazeLevel == 1 {
            let placements = Hex.directions.map { direction in
                (portal: direction + direction, anchor: direction)
            }.shuffled()
            guard placements.count >= 2 else { return }
            entranceHex = placements[0].portal
            entranceAnchor = placements[0].anchor
            exitHex = placements[1].portal
            exitAnchor = placements[1].anchor
            let portalsAreOpposite = entranceAnchor.q == -exitAnchor.q
                && entranceAnchor.r == -exitAnchor.r
            mazeSolutionCellCount = portalsAreOpposite
                ? Int.random(in: 4...7)
                : Int.random(in: 3...6)
            plannedMazePath = Self.exactMazePath(
                from: entranceAnchor,
                to: exitAnchor,
                cellCount: mazeSolutionCellCount,
                available: Set(mazeBoardCells)
            ) ?? Self.longRingPath(from: entranceAnchor, to: exitAnchor)
            return
        }

        let diskSets = mazeDiskCellSets
        guard diskSets.count == 2 else { return }
        let startPlacements = Self.boundaryPlacements(
            in: diskSets[0],
            board: Set(mazeBoardCells)
        ).shuffled()
        let goalPlacements = Self.boundaryPlacements(
            in: diskSets[1],
            board: Set(mazeBoardCells)
        ).shuffled()

        for start in startPlacements {
            for goal in goalPlacements where Self.hexDistance(start.portal, goal.portal) > 1 {
                for count in Array(4...min(10, mazeBoardCells.count)).shuffled() {
                    if let path = Self.exactMazePath(
                        from: start.anchor,
                        to: goal.anchor,
                        cellCount: count,
                        available: Set(mazeBoardCells),
                        requiredDiskSets: diskSets
                    ) {
                        entranceHex = start.portal
                        entranceAnchor = start.anchor
                        exitHex = goal.portal
                        exitAnchor = goal.anchor
                        mazeSolutionCellCount = count
                        plannedMazePath = path
                        return
                    }
                }
            }
        }
    }

    private func makeSolvableMaze() -> [Hex: [MazeConnection]] {
        var required: [Hex: [MazeConnection]] = [:]
        let solutionCells = plannedMazePath

        for index in solutionCells.indices {
            let cell = solutionCells[index]
            let previous = index == solutionCells.startIndex
                ? entranceHex
                : solutionCells[index - 1]
            let next = index == solutionCells.index(before: solutionCells.endIndex)
                ? exitHex
                : solutionCells[index + 1]
            required[cell] = [MazeConnection(
                firstSide: Self.side(from: cell, to: previous),
                secondSide: Self.side(from: cell, to: next)
            )]
        }

        return Dictionary(uniqueKeysWithValues: cells.map { cell in
            (cell, Self.makeMazeConnections(required: required[cell] ?? []))
        })
    }

    private static func longRingPath(from start: Hex, to end: Hex) -> [Hex] {
        let ring = cells(on: 1)
        guard let startIndex = ring.firstIndex(of: start),
              let endIndex = ring.firstIndex(of: end) else { return [start, end] }

        func path(step: Int) -> [Hex] {
            var result = [ring[startIndex]]
            var index = startIndex
            while index != endIndex {
                index = (index + step + ring.count) % ring.count
                result.append(ring[index])
            }
            return result
        }

        let clockwise = path(step: 1)
        let counterclockwise = path(step: -1)
        if clockwise.count == counterclockwise.count {
            return Bool.random() ? clockwise : counterclockwise
        }
        return clockwise.count > counterclockwise.count ? clockwise : counterclockwise
    }

    private static func exactMazePath(
        from start: Hex,
        to end: Hex,
        cellCount: Int,
        available: Set<Hex>,
        requiredDiskSets: [Set<Hex>] = []
    ) -> [Hex]? {
        func search(current: Hex, path: [Hex], visited: Set<Hex>) -> [Hex]? {
            if path.count == cellCount {
                guard current == end else { return nil }
                let pathSet = Set(path)
                let crossesEveryDisk = requiredDiskSets.allSatisfy {
                    pathSet.intersection($0).count >= 2
                }
                return crossesEveryDisk ? path : nil
            }
            guard current != end else { return nil }

            let neighbors = Hex.directions
                .map { current + $0 }
                .filter { available.contains($0) && !visited.contains($0) }
                .shuffled()

            for neighbor in neighbors {
                if neighbor == end, path.count + 1 != cellCount { continue }
                var nextVisited = visited
                nextVisited.insert(neighbor)
                if let result = search(
                    current: neighbor,
                    path: path + [neighbor],
                    visited: nextVisited
                ) {
                    return result
                }
            }
            return nil
        }

        return search(current: start, path: [start], visited: [start])
    }

    private static func boundaryPlacements(
        in preferredCells: Set<Hex>,
        board: Set<Hex>
    ) -> [(portal: Hex, anchor: Hex)] {
        preferredCells.flatMap { cell in
            Hex.directions.compactMap { direction in
                let portal = cell + direction
                return board.contains(portal) ? nil : (portal: portal, anchor: cell)
            }
        }
    }

    private static func hexDistance(_ first: Hex, _ second: Hex) -> Int {
        let q = first.q - second.q
        let r = first.r - second.r
        return max(abs(q), abs(r), abs(-q-r))
    }

    private func makeScrambledMaze() -> [Hex: [MazeConnection]] {
        for _ in 0..<40 {
            let solvedMaze = makeSolvableMaze()
            for _ in 0..<20 {
                let offsets = mazeTracks.map { _ in Int.random(in: 1...5) }
                let scrambled = Self.rotatedMaze(
                    solvedMaze,
                    tracks: mazeTracks,
                    steps: offsets
                )
                if Self.solutionPath(
                    in: scrambled,
                    entranceAnchor: entranceAnchor,
                    entranceHex: entranceHex,
                    exitAnchor: exitAnchor,
                    exitHex: exitHex
                ) == nil {
                    return scrambled
                }
            }
        }
        return Self.rotatedMaze(
            makeSolvableMaze(),
            tracks: mazeTracks,
            steps: mazeTracks.map { _ in 1 }
        )
    }

    private static func rotatedMaze(
        _ maze: [Hex: [MazeConnection]],
        tracks: [[Hex]],
        steps: [Int]
    ) -> [Hex: [MazeConnection]] {
        var result = maze
        for (trackIndex, track) in tracks.enumerated() {
            let offset = steps.indices.contains(trackIndex) ? steps[trackIndex] : 0
            let source = result
            for index in track.indices {
                let sourceIndex = (index - offset % track.count + track.count) % track.count
                result[track[index]] = source[track[sourceIndex]] ?? []
            }
        }
        return result
    }

    private func updateMazeSolution() {
        let solution = Self.solutionPath(
            in: mazeConnections,
            entranceAnchor: entranceAnchor,
            entranceHex: entranceHex,
            exitAnchor: exitAnchor,
            exitHex: exitHex
        )
        solvedMazeConnections = solution ?? [:]
        isMazeSolved = solution != nil
    }

    private static func solutionPath(
        in maze: [Hex: [MazeConnection]],
        entranceAnchor: Hex,
        entranceHex: Hex,
        exitAnchor: Hex,
        exitHex: Hex
    ) -> [Hex: Set<MazeConnection>]? {
        let boardCells = Set(maze.keys)
        let start = MazeEndpoint(
            cell: entranceAnchor,
            side: side(from: entranceAnchor, to: entranceHex)
        )
        let goalSide = side(from: exitAnchor, to: exitHex)
        var queue = [start]
        var visited: Set<MazeEndpoint> = [start]
        var parent: [MazeEndpoint: (MazeEndpoint, Hex, MazeConnection)] = [:]

        while !queue.isEmpty {
            let current = queue.removeFirst()
            for connection in maze[current.cell] ?? [] {
                let outgoingSide: Int
                if connection.firstSide == current.side {
                    outgoingSide = connection.secondSide
                } else if connection.secondSide == current.side {
                    outgoingSide = connection.firstSide
                } else {
                    continue
                }

                if current.cell == exitAnchor, outgoingSide == goalSide {
                    var solution: [Hex: Set<MazeConnection>] = [
                        current.cell: [connection]
                    ]
                    var step = current
                    while let previous = parent[step] {
                        solution[previous.1, default: []].insert(previous.2)
                        step = previous.0
                    }
                    return solution
                }

                let neighbor = neighbor(of: current.cell, across: outgoingSide)
                guard boardCells.contains(neighbor) else { continue }
                let next = MazeEndpoint(cell: neighbor, side: (outgoingSide + 3) % 6)
                if visited.insert(next).inserted {
                    parent[next] = (current, current.cell, connection)
                    queue.append(next)
                }
            }
        }
        return nil
    }

    private static func neighbor(of cell: Hex, across side: Int) -> Hex {
        let directionBySide = [
            Hex.directions[1], Hex.directions[0], Hex.directions[5],
            Hex.directions[4], Hex.directions[3], Hex.directions[2]
        ]
        return cell + directionBySide[side]
    }

    private static func side(from cell: Hex, to neighbor: Hex) -> Int {
        let direction = Hex(q: neighbor.q - cell.q, r: neighbor.r - cell.r)
        let sideByDirection = [1, 0, 5, 4, 3, 2]
        guard let index = Hex.directions.firstIndex(of: direction) else { return 0 }
        return sideByDirection[index]
    }

    private static func makeMazeConnections(
        required: [MazeConnection] = []
    ) -> [MazeConnection] {
        let desiredCount = Int.random(in: 1...3)
        let adjacentPairs = (0..<6).map {
            MazeConnection(firstSide: $0, secondSide: ($0 + 1) % 6)
        }
        let oppositePairs = (0..<3).map {
            MazeConnection(firstSide: $0, secondSide: $0 + 3)
        }
        let candidates = adjacentPairs + oppositePairs

        for _ in 0..<30 {
            var result = required
            var usedSides = Set(required.flatMap { [$0.firstSide, $0.secondSide] })
            var hasOppositeConnection = required.contains { isOpposite($0) }
            let targetCount = max(desiredCount, required.count)
            for candidate in candidates.shuffled() {
                let isOpposite = abs(candidate.firstSide - candidate.secondSide) == 3
                guard !usedSides.contains(candidate.firstSide),
                      !usedSides.contains(candidate.secondSide),
                      !(isOpposite && hasOppositeConnection),
                      !result.contains(where: { connectionsCross($0, candidate) }) else { continue }
                result.append(candidate)
                usedSides.insert(candidate.firstSide)
                usedSides.insert(candidate.secondSide)
                hasOppositeConnection = hasOppositeConnection || isOpposite
                if result.count == targetCount { return result }
            }
            if result.count >= required.count, !result.isEmpty { return result }
        }

        return required.isEmpty
            ? [MazeConnection(firstSide: 0, secondSide: 3)]
            : required
    }

    private static func isOpposite(_ connection: MazeConnection) -> Bool {
        abs(connection.firstSide - connection.secondSide) == 3
    }

    private static func connectionsCross(
        _ first: MazeConnection,
        _ second: MazeConnection
    ) -> Bool {
        let a = first.firstSide
        let b = first.secondSide
        let c = second.firstSide
        let d = second.secondSide
        return (a < c && c < b) != (a < d && d < b)
    }

    /// start：從殘局繼續時的剩餘秒數（至少 1 秒）；nil 用這關的時間上限
    private func startCountdown(from start: Double? = nil) {
        countdownTask?.cancel()
        remainingTime = start.map { max($0, 1) } ?? levelTimeLimit
        if isUntimed {   // 簡單模式：不倒數
            remainingTime = levelTimeLimit
            return
        }
        countdownTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, !self.isGameOver {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, !self.isGameOver else { return }
                // 平台暫停、消除動畫進行中、App 不在前景：都不倒數
                if self.isHostPaused || self.isResolving || self.isAppInactive || self.isHelpOpen { continue }
                self.remainingTime = max(0, self.remainingTime - 0.1)
                if self.remainingTime <= 0 {
                    self.endGame()
                }
            }
        }
    }

    private func endGame() {
        countdownTask?.cancel()
        gameSessionID = UUID()
        remainingTime = 0
        isGameOver = true
        isRotating = false
        isInteractiveDragging = false
        isResolving = false
        matches = []
        disappearingCells = []
        appearingCells = []
        comboMessage = "遊戲結束"
        clearSavedProgress()   // 這局結束了，沒有殘局
        onGameOver?(gameMode, score)
    }

    private func makeBoardWithoutMatches() -> [Hex: OrbColor] {
        var board: [Hex: OrbColor] = [:]

        for cell in cells.shuffled() {
            let color = activeColors.shuffled().first { candidate in
                // 放下去之後不能剛好湊成可以消除的一組
                connectedCount(
                    fromNeighborsOf: cell,
                    color: candidate,
                    in: board
                ) < minimumMatch - 1
            } ?? randomOrb()
            board[cell] = color
        }

        return board
    }

    private func connectedCount(
        fromNeighborsOf cell: Hex,
        color: OrbColor,
        in board: [Hex: OrbColor]
    ) -> Int {
        var visited: Set<Hex> = []
        var queue = Hex.directions
            .map { cell + $0 }
            .filter { board[$0] == color }

        while let current = queue.popLast() {
            guard visited.insert(current).inserted else { continue }
            for direction in Hex.directions {
                let neighbor = current + direction
                if board[neighbor] == color, !visited.contains(neighbor) {
                    queue.append(neighbor)
                }
            }
        }

        return visited.count
    }

    private func beginAutomaticResolution() {
        guard !matches.isEmpty, !isResolving else {
            if matches.isEmpty {
                comboCount = 0
                comboMessage = "輪到第 \(selectedRing) 圈"
            }
            return
        }
        isResolving = true
        resolveCurrentMatches()
    }

    private func resolveCurrentMatches() {
        guard !matches.isEmpty else {
            isResolving = false
            comboCount = 0
            completePendingRingChange()
            return
        }

        comboCount += 1
        comboMessage = comboCount > 1
            ? "COMBO ×\(comboCount)！"
            : "發現 \(matches.count) 顆連線！"

        Task { @MainActor in
            let sessionID = gameSessionID
            // Keep the matched group steadily illuminated before it disappears.
            try? await Task.sleep(for: .milliseconds(400))
            guard sessionID == gameSessionID, !isGameOver else { return }
            let removedCells = matches
            remainingTime += Double(matchGroupCount(in: removedCells))
            let baseScore = removedCells.count * removedCells.count * 10
            let awardedScore = baseScore * comboCount
            score += awardedScore
            for cell in removedCells {
                if let color = orbs[cell], collectedByColor[color] != nil {
                    collectedByColor[color, default: 0] += 1
                }
            }

            // Turn off the glow as the old pearls shrink away.
            withAnimation(.easeIn(duration: 0.3)) {
                matches = []
                disappearingCells = removedCells
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard sessionID == gameSessionID, !isGameOver else { return }

            // Swap in the new pearls at zero scale without exposing a frame at
            // full size, then animate them up to their resting size.
            var replacementTransaction = Transaction()
            replacementTransaction.disablesAnimations = true
            withTransaction(replacementTransaction) {
                disappearingCells = []
                appearingCells = removedCells
            }
            fillRemovedCells(removedCells)
            withAnimation(.easeOut(duration: 0.3)) {
                appearingCells = []
            }
            try? await Task.sleep(for: .milliseconds(300))
            guard sessionID == gameSessionID, !isGameOver else { return }

            matches = findMatches()
            if matches.isEmpty {
                comboMessage = comboCount > 1
                    ? "COMBO ×\(comboCount) · +\(awardedScore) 分"
                    : "+\(awardedScore) 分"
                isResolving = false
                comboCount = 0
                if hasCompletedLevel {
                    isRingChangePending = false
                    if showsLevelClear {
                        beginLevelClear()   // 先顯示過關卡片，再進下一關
                    } else {
                        level += 1
                        startLevel()
                    }
                } else {
                    completePendingRingChange()
                }
            } else {
                resolveCurrentMatches()
            }
        }
    }

    /// 消除後補上新的珠子。refillAvoidsMatches：補上的不會跟旁邊一樣的連在一起（不會自己再消除）
    private func fillRemovedCells(_ removedCells: Set<Hex>) {
        guard refillAvoidsMatches else {
            for cell in removedCells { orbs[cell] = randomOrb() }
            return
        }
        var board = orbs
        for cell in removedCells { board[cell] = nil }
        for cell in removedCells.shuffled() {
            let color = activeColors.shuffled().first { candidate in
                connectedCount(fromNeighborsOf: cell, color: candidate, in: board) < minimumMatch - 1
            } ?? randomOrb()
            board[cell] = color
        }
        for cell in removedCells { orbs[cell] = board[cell] }
    }

    /// 過關卡片：倒數停掉，3 秒後（或玩家點一下）進下一關
    private func beginLevelClear() {
        countdownTask?.cancel()
        let clearedLevel = level
        let session = gameSessionID
        levelClearShown = clearedLevel
        comboMessage = "過關！"
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard let self, self.gameSessionID == session, self.levelClearShown == clearedLevel else { return }
            self.advanceFromLevelClear()
        }
    }

    /// 關掉過關卡片，進下一關
    func advanceFromLevelClear() {
        guard levelClearShown != nil else { return }
        levelClearShown = nil
        level += 1
        startLevel()
    }

    private var hasCompletedLevel: Bool {
        activeColors.allSatisfy { collectedByColor[$0, default: 0] >= collectionTarget }
    }

    private func matchGroupCount(in matchedCells: Set<Hex>) -> Int {
        var remaining = matchedCells
        var count = 0

        while let start = remaining.first {
            count += 1
            let color = orbs[start]
            var queue = [start]
            remaining.remove(start)

            while let current = queue.popLast() {
                for direction in Hex.directions {
                    let neighbor = current + direction
                    if remaining.contains(neighbor), orbs[neighbor] == color {
                        remaining.remove(neighbor)
                        queue.append(neighbor)
                    }
                }
            }
        }

        return count
    }

    private func finishRotation() {
        if gameMode.isMaze {
            matches = []
            isRingChangePending = false
            comboMessage = isMazeSolved ? "迷宮連線完成！" : "旋轉外圈，連接 START 與 GOAL"
            return
        }
        isRingChangePending = true
        if matches.isEmpty {
            completePendingRingChange()
        } else {
            beginAutomaticResolution()
        }
    }

    private func completePendingRingChange() {
        guard isRingChangePending else {
            comboMessage = "輪到第 \(selectedRing) 圈"
            return
        }
        isRingChangePending = false
        if gameMode == .alternatingRings {
            selectedRing = ringCount
            comboMessage = "轉動最外圈"
        } else {
            selectNextRing()
        }
    }

    private func selectNextRing() {
        let choices = (1...ringCount).filter { $0 != selectedRing }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            selectedRing = choices.randomElement() ?? selectedRing
            selectedRingScale = 1
        }
        comboMessage = "輪到第 \(selectedRing) 圈"

        withAnimation(.spring(response: 0.2, dampingFraction: 0.58)) {
            selectedRingScale = 1.3
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                selectedRingScale = 1.1
            }
        }
    }

    private func findMatches() -> Set<Hex> {
        let available = Set(orbs.keys)
        var visited: Set<Hex> = []
        var result: Set<Hex> = []
        for start in available where !visited.contains(start) {
            guard let color = orbs[start] else { continue }
            var group: Set<Hex> = []
            var queue = [start]
            visited.insert(start)
            while let current = queue.popLast() {
                group.insert(current)
                for direction in Hex.directions {
                    let next = current + direction
                    if available.contains(next), !visited.contains(next), orbs[next] == color {
                        visited.insert(next)
                        queue.append(next)
                    }
                }
            }
            if group.count >= minimumMatch { result.formUnion(group) }
        }
        return result
    }

    static func cells(on radius: Int) -> [Hex] {
        guard radius > 0 else { return [Hex(q: 0, r: 0)] }
        var result: [Hex] = []
        var hex = Hex(q: -radius, r: radius)
        for directionIndex in 0..<6 {
            for _ in 0..<radius {
                result.append(hex)
                hex = hex + Hex.directions[directionIndex]
            }
        }
        return result
    }

    static func cells(on radius: Int, around center: Hex) -> [Hex] {
        cells(on: radius).map { center + $0 }
    }
}
