import SwiftUI
import UIKit
import KTCore

struct GameView: View {
    /// 模型由外層（GemSpinHostController）建立，平台才能在暫停／離開時控制它
    @ObservedObject var game: GameModel

    var body: some View {
        GeometryReader { proxy in
            let isWide = proxy.size.width > 700
            ZStack {
                LinearGradient(
                    colors: GemSpinStyle.backgroundColors,
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                if game.isShowingMainMenu {
                    mainMenu
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else if GemSpinStyle.elegant && !isWide && !game.gameMode.isMaze {
                    // 動物拼拼版：版面跟動物消消一樣（上方按鈕列、分數卡、白色棋盤卡）
                    popLayout
                } else if isWide {
                    HStack(spacing: 34) {
                        boardPanel
                        sidePanel.frame(width: min(330, proxy.size.width * 0.34))
                    }
                    .padding(36)
                } else {
                    let hudHeight = min(max(proxy.size.height * 0.105, 88), 112)
                    VStack(spacing: 14) {
                        header
                            .frame(height: hudHeight)
                        boardPanel
                        controls
                            .frame(height: hudHeight)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                }
            }
            .overlay {
                // 過關卡片（跟動物消消一樣）
                if let cleared = game.levelClearShown {
                    levelClearOverlay(level: cleared)
                        .transition(.opacity)
                } else if let intro = game.levelIntroShown {
                    // 新的一關：關卡任務（跟動物消消一樣，2 秒後或點一下開始）
                    levelIntroOverlay(level: intro)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.25), value: game.levelClearShown)
            .animation(.easeOut(duration: 0.2), value: game.levelIntroShown)
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { _ in game.moveMazeBall() },
                isEnabled: game.gameMode == .autoMaze && !game.isShowingMainMenu
            )
        }
        .alert("遊戲結束", isPresented: $game.isGameOver) {
            Button("重新開始") {
                game.restartGame()
            }
            Button(game.isEmbedded ? "返回主畫面" : "返回主選單", role: .cancel) {
                game.leave()
            }
        } message: {
            Text(game.isEmbedded ? "時間到了！要重新挑戰，還是返回主畫面？" : "時間到了！要重新挑戰，還是返回主選單？")
        }
        .alert("抵達 GOAL", isPresented: $game.hasBallReachedGoal) {
            Button("重新遊玩") {
                game.refreshMaze()
            }
            Button("返回主選單", role: .cancel) {
                game.returnToMainMenu()
            }
        } message: {
            Text("成功帶領小球抵達終點！")
        }
    }

    // MARK: - 動物消消風格的版面（嵌入動物拼拼、直向）

    private var popLayout: some View {
        VStack(spacing: 16) {
            popTopBar
            popScoreCard
            popBoardCard
            Text(game.comboMessage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(game.matches.isEmpty ? GemSpinStyle.secondaryText : GemSpinStyle.highlight)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if game.showsShuffle {
                shuffleButton
            }
            Spacer(minLength: 0)
        }
    }

    /// 「隨機」按鈕：大小、樣式跟動物消消的「尋找」一樣（62pt 圓形按鈕＋右上角剩餘次數＋下方小字）
    private var shuffleButton: some View {
        let left = game.shufflesLeft
        let usedUp = (left ?? 1) <= 0
        return VStack(spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { game.shuffleBoard() }
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(GemSpinStyle.text)
                    .frame(width: 62, height: 62)
                    .background(GemSpinStyle.surface, in: Circle())
                    .overlay(alignment: .topTrailing) {
                        if let left {
                            Text(verbatim: "\(left)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(GemSpinStyle.onAccent)
                                .padding(.horizontal, 6)
                                .frame(minWidth: 22, minHeight: 22)
                                .background(GemSpinStyle.timer, in: Capsule())
                                .offset(x: 5, y: -5)
                        }
                    }
            }
            .buttonStyle(.plain)
            .opacity(usedUp ? 0.4 : 1)
            .disabled(!game.canShuffle)
            .accessibilityLabel(left.map { "隨機，剩 \($0) 次" } ?? "隨機")
            caption("SHUFFLE")
        }
        .padding(.top, 4)
    }

    /// 上方：左「☰ 主畫面」、中間「Level N」、右「？」（位置跟動物消消一樣）
    private var popTopBar: some View {
        ZStack {
            Text(verbatim: "Level \(game.level)")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(GemSpinStyle.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, HomeMenuButtonStyle.size.width + 10)
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) { game.leave() }
                } label: {
                    HomeMenuButtonLabel(game.homeButtonTitle ?? "☰")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回主畫面")
                Spacer()
                if let onHelp = game.onHelpRequest {
                    Button(action: onHelp) {
                        HomeMenuButtonLabel("？", width: HomeMenuButtonStyle.helpSize.width)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("新手教學")
                }
            }
        }
        .frame(height: 48)
        .padding(.horizontal, HomeMenuButtonStyle.leadingInset)
        .padding(.top, HomeMenuButtonStyle.centerFromTop - 24)
    }

    private func caption(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 12, weight: .medium))
            .tracking(2)
            .foregroundStyle(GemSpinStyle.secondaryText)
    }

    /// 分數卡：左邊分數／最高分，右邊目標與每種動物的收集數，下面是時間條
    private var popScoreCard: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    caption("SCORE")
                    Text(verbatim: "\(game.score)")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(GemSpinStyle.text)
                    Text(verbatim: "HIGH")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(GemSpinStyle.secondaryText)
                    Text(verbatim: "\(max(game.highScore, game.score))")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(GemSpinStyle.secondaryText)
                }
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 8) {
                    Text(verbatim: "TARGET x \(game.collectionTarget)")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(GemSpinStyle.text)
                    // 每排最多 5 隻（10 種動物 = 2 排 × 5）
                    let columns = min(5, max(game.colorCount, 1))
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(34), spacing: 6), count: columns),
                              alignment: .trailing, spacing: 6) {
                        ForEach(game.activeColors, id: \.rawValue) { orb in
                            let count = game.collectedByColor[orb, default: 0]
                            VStack(spacing: 2) {
                                popOrbIcon(orb, size: 30)
                                Text(verbatim: "\(count)/\(game.collectionTarget)")
                                    .font(.system(size: 12, weight: .bold))
                                    .minimumScaleFactor(0.7)
                                    .lineLimit(1)
                                    .foregroundStyle(count >= game.collectionTarget
                                                     ? GemSpinStyle.timer : GemSpinStyle.text)
                            }
                        }
                    }
                    .frame(maxWidth: CGFloat(columns) * 34 + CGFloat(columns - 1) * 6)
                }
            }
            if !game.isUntimed {
                ProgressView(value: game.timeProgress)
                    .tint(game.timeProgress < 0.2 ? GemSpinStyle.timerWarning : GemSpinStyle.timer)
                    .background(GemSpinStyle.track, in: Capsule())
                    .scaleEffect(x: 1, y: 2.5)
                    .padding(.horizontal, 4)
                    .animation(.linear(duration: 0.1), value: game.timeProgress)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 20)
        .background(GemSpinStyle.surface, in: RoundedRectangle(cornerRadius: 26))
        .padding(.horizontal, 18)
    }

    private func popOrbIcon(_ orb: OrbColor, size: CGFloat) -> some View {
        // 跟棋盤上的珠子一樣：實心底色、俐落邊框，沒有漸層光暈
        Circle()
            .fill(orb.color)
            .overlay(Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: 1))
            .overlay {
                if let image = game.artwork(for: orb) {
                    Image(uiImage: image).resizable().scaledToFit().padding(2)
                }
            }
            .frame(width: size, height: size)
    }

    /// 關卡任務卡片：遮罩（不模糊）＋圓角卡片：LEVEL N、TARGET x N、這關要收集的動物（每排 5 隻）
    private func levelIntroOverlay(level: Int) -> some View {
        let columns = min(5, max(game.colorCount, 1))
        return ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(verbatim: "LEVEL \(level)")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(GemSpinStyle.text)
                Text(verbatim: "TARGET x \(game.collectionTarget)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(GemSpinStyle.text)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: 10), count: columns), spacing: 10) {
                    ForEach(game.activeColors, id: \.rawValue) { orb in
                        popOrbIcon(orb, size: 36)
                    }
                }
                .frame(width: CGFloat(columns) * 36 + CGFloat(columns - 1) * 10)
                .padding(.top, 2)
            }
            .padding(20)
            .background(GemSpinStyle.surface, in: RoundedRectangle(cornerRadius: 20))
            .padding(.horizontal, 28)
        }
        .contentShape(Rectangle())
        .onTapGesture { game.dismissLevelIntro() }
    }

    /// 過關卡片：遮罩＋圓角卡片（LEVEL N、Clear!、這關的動物、點一下繼續）＋彩帶
    private func levelClearOverlay(level: Int) -> some View {
        ZStack {
            Color.black.opacity(0.28).ignoresSafeArea()
            ConfettiView()
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(GemSpinStyle.timer)
                VStack(spacing: 4) {
                    caption("LEVEL \(level)")
                    Text(verbatim: "Clear!")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(GemSpinStyle.text)
                }
                let columns = min(5, max(game.colorCount, 1))
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 6), count: columns), spacing: 6) {
                    ForEach(game.activeColors, id: \.rawValue) { orb in
                        popOrbIcon(orb, size: 32)
                    }
                }
                .frame(width: CGFloat(columns) * 32 + CGFloat(columns - 1) * 6)
                .padding(.vertical, 8)
                Text(verbatim: "Tap to continue")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(GemSpinStyle.secondaryText)
            }
            .padding(.horizontal, 30)
            .padding(.top, 26)
            .padding(.bottom, 22)
            .background(GemSpinStyle.surface, in: RoundedRectangle(cornerRadius: 26))
        }
        .contentShape(Rectangle())
        .onTapGesture { game.advanceFromLevelClear() }
    }

    /// 棋盤卡：白色圓角，深色模式也維持淺色（跟動物消消一樣）
    private var popBoardCard: some View {
        HexBoard(game: game)
            .aspectRatio(1, contentMode: .fit)
            .padding(8)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 28))
            .environment(\.colorScheme, .light)
            .padding(.horizontal, 10)
    }

    private var mainMenu: some View {
        ScrollView {
            VStack(spacing: 34) {
                VStack(spacing: 8) {
                    Text("寶石旋轉")
                        .font(.system(size: 42, weight: .black, design: .rounded))
                        .tracking(2)
                    Text("旋轉軌道 · 連結色彩")
                        .font(.subheadline.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.45))
                }

                // 打發時間版只收錄「單軌」與「交錯軌道」兩種模式
                VStack(spacing: 14) {
                    modeButton(
                        title: "單軌模式",
                        subtitle: "每次轉動一條指定軌道",
                        mode: .singleRing,
                        colors: [.purple, .blue]
                    )
                    modeButton(
                        title: "交錯軌道模式",
                        subtitle: "五圈同步、相鄰軌道反向",
                        mode: .alternatingRings,
                        colors: [.orange, .pink]
                    )
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity)
        }
    }

    private func modeButton(
        title: String,
        subtitle: String,
        mode: GameMode,
        colors: [Color]
    ) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.25)) {
                game.startGame(mode: mode)
            }
        } label: {
            VStack(spacing: 3) {
                Text(title).font(.headline.weight(.bold))
                Text(subtitle)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .frame(maxWidth: 250)
            .padding(.vertical, 13)
            .background(
                LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing),
                in: Capsule()
            )
            .shadow(color: colors[0].opacity(0.34), radius: 12, y: 5)
        }
        .buttonStyle(.plain)
    }

    private var boardPanel: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            HexBoard(game: game)
                .frame(width: size, height: size)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 720, maxHeight: 720)
    }

    private var sidePanel: some View {
        VStack(spacing: 26) {
            header
            Spacer()
            VStack(alignment: .leading, spacing: 14) {
                Text("HOW TO PLAY").font(.caption.weight(.bold)).tracking(2).foregroundStyle(GemSpinStyle.ink.opacity(0.45))
                Label(
                    game.gameMode == .autoMaze
                        ? "轉盤會自動順時針旋轉"
                        : (game.gameMode.isMaze
                            ? (game.mazeLevel == 2 ? "拖曳左右轉盤個別旋轉" : "拖曳外圍六格旋轉")
                            : (game.gameMode == .alternatingRings ? "轉動最外圈帶動所有軌道" : "轉動指定軌道")),
                    systemImage: "hexagon"
                )
                Label(
                    game.gameMode == .autoMaze
                        ? "觸碰螢幕任意處控制小球前進"
                        : (game.gameMode.isMaze
                        ? (game.mazeLevel == 2
                            ? "兩盤以 \(game.mazeConnectorCount) 格連接"
                            : "中心固定，外圈只有一排")
                        : (game.gameMode == .alternatingRings
                            ? "奇數圈同向、偶數圈反向"
                            : "每次轉完隨機換一條軌道")),
                    systemImage: "arrow.triangle.2.circlepath"
                )
                Label("每色累積達標即可過關", systemImage: "sparkles")
            }
            .font(.subheadline.weight(.medium))
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer()
            controls
            if game.showsShuffle {   // iPad 橫向版面：隨機按鈕放在右側面板最下面
                shuffleButton
            }
        }
        .padding(26)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30))
    }

    private var header: some View {
        VStack(spacing: 9) {
            HStack {
                // 回到模式選單（單軌／交錯軌道）；嵌入動物拼拼時直接離開遊戲
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        game.leave()
                    }
                } label: {
                    if let title = game.homeButtonTitle {
                        // 嵌入動物拼拼：跟動物拼拼一樣的「☰ 主畫面」
                        HomeMenuButtonLabel(title)
                    } else {
                        Image(systemName: "chevron.left")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(GemSpinStyle.ink.opacity(0.8))
                            .frame(width: 32, height: 32)
                            .background(GemSpinStyle.ink.opacity(0.12), in: Circle())
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(game.isEmbedded ? "返回主畫面" : "回到模式選單")
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: game.displayTitle).font(.system(.title2, design: .rounded, weight: .black)).tracking(1.2)
                    Text("LEVEL \(game.level) · \(game.colorCount) \(game.usesArtwork ? "ANIMALS" : "COLORS") · GOAL \(game.collectionTarget)")
                        .font(.caption2.weight(.bold)).tracking(1.4).foregroundStyle(GemSpinStyle.ink.opacity(0.5))
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(game.score)").font(.system(.title2, design: .rounded, weight: .bold))
                    Text("SCORE").font(.caption2.weight(.bold)).foregroundStyle(GemSpinStyle.ink.opacity(0.45))
                }
                // 右上角：新手教學（外層有給說明頁才顯示）
                if let onHelp = game.onHelpRequest {
                    Button(action: onHelp) {
                        HomeMenuButtonLabel("？", width: HomeMenuButtonStyle.helpSize.width)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("新手教學")
                    .padding(.leading, 6)
                }
            }
            if !game.gameMode.isMaze, !game.isUntimed {   // 簡單模式不限時：不顯示時間條
                ProgressView(value: game.timeProgress)
                    .tint(game.timeProgress < 0.2 ? GemSpinStyle.timerWarning : GemSpinStyle.timer)
                    .animation(.linear(duration: 0.1), value: game.timeProgress)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            Text(game.comboMessage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(game.matches.isEmpty ? GemSpinStyle.ink.opacity(0.65) : GemSpinStyle.highlight)
                .lineLimit(1)

            if game.gameMode.isMaze {
                HStack(spacing: 8) {
                    ForEach(1...2, id: \.self) { level in
                        Button("關卡 \(level)") {
                            game.setMazeLevel(level)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(game.mazeLevel == level ? .black : .white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            game.mazeLevel == level ? Color.white : Color.white.opacity(0.14),
                            in: Capsule()
                        )
                    }
                    Button {
                        game.refreshMaze()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.black))
                            .foregroundStyle(.black)
                            .padding(8)
                            .background(.white, in: Circle())
                    }
                    if game.gameMode == .autoMaze {
                        Button {
                            game.restartMazeBall()
                        } label: {
                            Label("重來", systemImage: "arrow.uturn.backward")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(.red.opacity(0.8), in: Capsule())
                        }
                    }
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 5) {
                    ProgressView(value: collectionProgress)
                        .tint(GemSpinStyle.ink.opacity(0.6))
                    // 動物版有 15 種：排 5 欄、3 列
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: game.usesArtwork ? 4 : 8),
                                       count: game.usesArtwork ? 5 : 4),
                        spacing: game.usesArtwork ? 2 : 4
                    ) {
                        ForEach(game.activeColors, id: \.rawValue) { orb in
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(
                                        RadialGradient(
                                            colors: [.white.opacity(0.9), orb.color, orb.color.opacity(0.62)],
                                            center: .topLeading,
                                            startRadius: 0,
                                            endRadius: 10
                                        )
                                    )
                                    .overlay {
                                        if let image = game.artwork(for: orb) {
                                            Image(uiImage: image).resizable().scaledToFit().padding(0.5)
                                        }
                                    }
                                    .frame(width: game.usesArtwork ? 16 : 12, height: game.usesArtwork ? 16 : 12)
                                Text("\(game.collectedByColor[orb, default: 0])/\(game.collectionTarget)")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(GemSpinStyle.ink.opacity(0.5))
                                    .minimumScaleFactor(0.75)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
    }

    private var collectionProgress: Double {
        let required = max(game.collectionTarget * game.colorCount, 1)
        let collected = game.activeColors.reduce(0) {
            $0 + min(game.collectedByColor[$1, default: 0], game.collectionTarget)
        }
        return Double(collected) / Double(required)
    }

}

private struct HexBoard: View {
    @ObservedObject var game: GameModel

    var body: some View {
        GeometryReader { proxy in
            let maxRadius = CGFloat(game.ringCount * 2 + 1)
            // 動物版：外圍留白縮小，珠子放大一點
            let edge: CGFloat = GemSpinStyle.elegant ? 0.3 : 1
            let hexSize = game.gameMode.isMaze
                ? min(proxy.size.width, proxy.size.height) / (game.mazeLevel == 1 ? 9 : 14)
                : min(proxy.size.width / (sqrt(3) * maxRadius + edge),
                      proxy.size.height / (1.5 * CGFloat(game.ringCount * 2) + 1 + edge))
            let orbScale: CGFloat = GemSpinStyle.elegant ? 0.98 : 0.94
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)

            ZStack {
                if game.gameMode.isMaze {
                    portalTile(
                        at: game.entranceHex,
                        label: "START",
                        color: .gray,
                        size: hexSize,
                        center: center
                    )
                    portalTile(
                        at: game.exitHex,
                        label: "GOAL",
                        color: .red,
                        size: hexSize,
                        center: center
                    )
                }

                ForEach(game.cells) { cell in
                    let point = animatedPosition(for: cell, size: hexSize, center: center)
                    CellView(
                        orb: game.orbs[cell] ?? .red,
                        artwork: game.orbs[cell].flatMap { game.artwork(for: $0) },
                        matched: game.matches.contains(cell),
                        disappearing: game.disappearingCells.contains(cell),
                        appearing: game.appearingCells.contains(cell),
                        selected: cell.ring == game.selectedRing && !game.isResolving,
                        selectedScale: game.selectedRingScale,
                        isSevenHexMode: game.gameMode.isMaze,
                        mazeConnections: game.mazeConnections[cell] ?? [],
                        solvedMazeConnections: game.solvedMazeConnections[cell] ?? []
                    )
                    .frame(
                        width: hexSize * (game.gameMode.isMaze ? 2 : sqrt(3) * orbScale),
                        height: hexSize * (game.gameMode.isMaze ? sqrt(3) : 2 * orbScale)
                    )
                    .position(point)
                }

                if game.gameMode == .autoMaze {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [.white, .yellow, .orange],
                                center: .topLeading,
                                startRadius: 0,
                                endRadius: hexSize * 0.18
                            )
                        )
                        .overlay(Circle().stroke(.black, lineWidth: 2))
                        .frame(width: hexSize * 0.3, height: hexSize * 0.3)
                        .position(mazeBallPosition(size: hexSize, center: center))
                        .shadow(color: .yellow.opacity(0.7), radius: 7)
                }

            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        guard game.gameMode != .autoMaze else {
                            return
                        }
                        if !game.isInteractiveDragging {
                            game.beginInteractiveDrag(
                                mazeDisk: nearestMazeDisk(
                                    to: value.startLocation,
                                    size: hexSize,
                                    center: center
                                )
                            )
                        }
                        game.updateInteractiveDrag(
                            steps: dragSteps(
                                for: value,
                                center: rotationCenter(size: hexSize, boardCenter: center)
                            )
                        )
                    }
                    .onEnded { value in
                        game.endInteractiveDrag()
                    }
            )
        }
        .accessibilityLabel("六角環形遊戲棋盤")
    }

    private func portalTile(
        at hex: Hex,
        label: String,
        color: Color,
        size: CGFloat,
        center: CGPoint
    ) -> some View {
        HexagonShape(rotation: .pi / 6)
            .fill(color)
            .overlay(HexagonShape(rotation: .pi / 6).stroke(.black, lineWidth: 3))
            .overlay(
                Text(label)
                    .font(.system(size: max(10, size * 0.2), weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.65)
                    .padding(.horizontal, 8)
            )
            .frame(width: size * 2, height: size * sqrt(3))
            .position(position(for: hex, size: size, center: center))
            .accessibilityLabel(label)
    }

    private func position(for hex: Hex, size: CGFloat, center: CGPoint) -> CGPoint {
        let point = CGPoint(
            x: center.x + size * sqrt(3) * (CGFloat(hex.q) + CGFloat(hex.r) / 2),
            y: center.y + size * 1.5 * CGFloat(hex.r)
        )
        guard game.gameMode.isMaze else { return point }

        let angle = CGFloat.pi / 6
        let x = point.x - center.x
        let y = point.y - center.y
        return CGPoint(
            x: center.x + x * cos(angle) - y * sin(angle),
            y: center.y + x * sin(angle) + y * cos(angle)
        )
    }

    private func animatedPosition(for cell: Hex, size: CGFloat, center: CGPoint) -> CGPoint {
        let start = position(for: cell, size: size, center: center)
        let offset = game.gameMode.isMaze
            ? game.animatedMazeDragOffset(for: cell)
            : game.animatedDragOffset(for: cell.ring)
        guard offset != 0 else { return start }

        let track = game.gameMode.isMaze
            ? (game.mazeTrack(containing: cell) ?? [])
            : GameModel.cells(on: cell.ring)
        guard let index = track.firstIndex(of: cell) else { return start }
        let destination = CGFloat(index) + offset
        let lowerStep = Int(floor(destination))
        let progress = destination - CGFloat(lowerStep)
        let lowerIndex = (lowerStep % track.count + track.count) % track.count
        let upperIndex = (lowerIndex + 1) % track.count
        let lowerPoint = position(for: track[lowerIndex], size: size, center: center)
        let upperPoint = position(for: track[upperIndex], size: size, center: center)
        return CGPoint(
            x: lowerPoint.x + (upperPoint.x - lowerPoint.x) * progress,
            y: lowerPoint.y + (upperPoint.y - lowerPoint.y) * progress
        )
    }

    private func dragSteps(
        for value: DragGesture.Value,
        center: CGPoint
    ) -> CGFloat {
        let track = game.gameMode.isMaze
            ? (game.mazeTracks.indices.contains(game.activeMazeDisk)
                ? game.mazeTracks[game.activeMazeDisk]
                : [])
            : GameModel.cells(on: game.selectedRing)
        guard !track.isEmpty else { return 0 }

        let startAngle = atan2(
            value.startLocation.y - center.y,
            value.startLocation.x - center.x
        )
        let currentAngle = atan2(
            value.location.y - center.y,
            value.location.x - center.x
        )
        var angleDelta = currentAngle - startAngle
        if angleDelta > .pi { angleDelta -= 2 * .pi }
        if angleDelta < -.pi { angleDelta += 2 * .pi }

        let radiansPerStep = 2 * CGFloat.pi / CGFloat(track.count)
        return -angleDelta / radiansPerStep
    }

    private func nearestMazeDisk(
        to point: CGPoint,
        size: CGFloat,
        center: CGPoint
    ) -> Int {
        guard game.gameMode.isMaze else { return 0 }
        return game.mazeDiskCenters.indices.min { first, second in
            let firstPoint = position(for: game.mazeDiskCenters[first], size: size, center: center)
            let secondPoint = position(for: game.mazeDiskCenters[second], size: size, center: center)
            return hypot(point.x - firstPoint.x, point.y - firstPoint.y)
                < hypot(point.x - secondPoint.x, point.y - secondPoint.y)
        } ?? 0
    }

    private func rotationCenter(size: CGFloat, boardCenter: CGPoint) -> CGPoint {
        guard game.gameMode.isMaze else { return boardCenter }
        return position(
            for: game.mazeRotationCenter(for: game.activeMazeDisk),
            size: size,
            center: boardCenter
        )
    }

    private func mazeBallPosition(size: CGFloat, center: CGPoint) -> CGPoint {
        guard let segment = game.ballSegment else {
            if game.ballCell == game.entranceHex || game.ballCell == game.exitHex {
                return position(for: game.ballCell, size: size, center: center)
            }
            if let side = game.ballIncomingSide {
                return mazeSidePoint(
                    cell: game.ballCell,
                    side: side,
                    size: size,
                    center: center
                )
            }
            return position(for: game.ballCell, size: size, center: center)
        }

        let cellCenter = position(for: segment.cell, size: size, center: center)
        let start = mazeSidePoint(
            cell: segment.cell,
            side: segment.fromSide,
            size: size,
            center: center
        )
        let toSide = segment.connection.firstSide == segment.fromSide
            ? segment.connection.secondSide
            : segment.connection.firstSide
        let end = mazeSidePoint(
            cell: segment.cell,
            side: toSide,
            size: size,
            center: center
        )
        let progress = game.ballProgress
        let sideDifference = abs(segment.fromSide - toSide)
        let isOpposite = sideDifference == 3
        guard !isOpposite else {
            return CGPoint(
                x: start.x + (end.x - start.x) * progress,
                y: start.y + (end.y - start.y) * progress
            )
        }

        let pull: CGFloat = 0.58
        let control1 = CGPoint(
            x: start.x + (cellCenter.x - start.x) * pull,
            y: start.y + (cellCenter.y - start.y) * pull
        )
        let control2 = CGPoint(
            x: end.x + (cellCenter.x - end.x) * pull,
            y: end.y + (cellCenter.y - end.y) * pull
        )
        let inverse = 1 - progress
        return CGPoint(
            x: inverse * inverse * inverse * start.x
                + 3 * inverse * inverse * progress * control1.x
                + 3 * inverse * progress * progress * control2.x
                + progress * progress * progress * end.x,
            y: inverse * inverse * inverse * start.y
                + 3 * inverse * inverse * progress * control1.y
                + 3 * inverse * progress * progress * control2.y
                + progress * progress * progress * end.y
        )
    }

    private func mazeSidePoint(
        cell: Hex,
        side: Int,
        size: CGFloat,
        center: CGPoint
    ) -> CGPoint {
        let cellCenter = position(for: cell, size: size, center: center)
        let angle = CGFloat(side) * .pi / 3 - .pi / 6
        let apothem = size * sqrt(3) / 2
        return CGPoint(
            x: cellCenter.x + apothem * cos(angle),
            y: cellCenter.y + apothem * sin(angle)
        )
    }
}

private struct CellView: View {
    let orb: OrbColor
    /// 動物頭貼（嵌入動物拼拼時）；nil 只畫珠子
    let artwork: UIImage?
    let matched: Bool
    let disappearing: Bool
    let appearing: Bool
    let selected: Bool
    let selectedScale: CGFloat
    let isSevenHexMode: Bool
    let mazeConnections: [MazeConnection]
    let solvedMazeConnections: Set<MazeConnection>

    var body: some View {
        Group {
            if isSevenHexMode {
                HexagonShape(rotation: .pi / 6)
                    .fill(.white)
                    .overlay(HexagonShape(rotation: .pi / 6).stroke(.black, lineWidth: 3))
                    .overlay(
                        MazeConnectionsView(
                            connections: mazeConnections,
                            solvedConnections: solvedMazeConnections
                        )
                    )
                    .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
            } else {
                orbView
            }
        }
        .scaleEffect(
            isSevenHexMode ? 0.985 : ((disappearing || appearing) ? 0.01 : (selected ? selectedScale : (matched ? 1.06 : 1)))
        )
        .animation(.easeOut(duration: 0.16), value: matched)
        .animation(.easeIn(duration: 0.3), value: disappearing)
        .animation(.easeOut(duration: 0.3), value: appearing)
    }

    @ViewBuilder
    private var orbView: some View {
        if GemSpinStyle.elegant {
            crispOrbView
        } else {
            classicOrbView
        }
    }

    /// 動物版：實心高對比底色＋俐落的邊框，沒有漸層、陰影、光暈，邊緣清楚。
    /// 選到的那圈：白色內框；配對成功：粗白框（都不模糊）
    private var crispOrbView: some View {
        Circle()
            .fill(orb.color)
            .overlay(
                Circle().strokeBorder(
                    matched || selected ? Color.white : Color.black.opacity(0.18),
                    lineWidth: matched ? 4 : (selected ? 3 : 1.5)
                )
            )
            .overlay {
                if let artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFit()
                        .padding(3)
                }
            }
            .padding(1)
    }

    private var classicOrbView: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [.white.opacity(0.9), orb.color, orb.color.opacity(0.62)],
                    center: .topLeading,
                    startRadius: 0,
                    endRadius: 28
                )
            )
            .padding(1.5)
            .shadow(
                color: matched
                    ? orb.color
                    : (selected ? orb.color.opacity(0.52) : .black.opacity(0.5)),
                radius: matched ? 13 : (selected ? 6 : 2)
            )
            .overlay(
                Circle()
                    .stroke(
                        matched ? .white : .white.opacity(0.2),
                        lineWidth: matched ? 2.5 : 0.7
                    )
                    .padding(1.5)
            )
            .overlay {
                // 珠子的顏色當底，動物頭貼疊在上面（顏色＋動物一起看比較好認）
                if let artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFit()
                        .padding(4)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 0.5)
                }
            }
            .brightness(selected ? 0.07 : 0)
            .saturation(selected ? 1.12 : 1)
    }
}

private struct MazeConnectionsView: View {
    let connections: [MazeConnection]
    let solvedConnections: Set<MazeConnection>

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                connectionPath(in: proxy.size, connections: connections)
                    .stroke(.black, style: lineStyle)
                connectionPath(in: proxy.size, connections: connections.filter(solvedConnections.contains))
                    .stroke(.yellow, style: lineStyle)
            }
        }
        .allowsHitTesting(false)
    }

    private var lineStyle: StrokeStyle {
        StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
    }

    private func connectionPath(
        in size: CGSize,
        connections: [MazeConnection]
    ) -> Path {
        Path { path in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width / 2, size.height / sqrt(3))
                let vertices = (0..<6).map { index in
                    point(
                        angle: CGFloat(index) * .pi / 3 - .pi / 3,
                        radius: radius,
                        center: center
                    )
                }
                let sideMidpoints = (0..<6).map { index in
                    midpoint(vertices[index], vertices[(index + 1) % 6])
                }

                for connection in connections {
                    let start = sideMidpoints[connection.firstSide]
                    let end = sideMidpoints[connection.secondSide]
                    path.move(to: start)

                    if sideDistance(connection.firstSide, connection.secondSide) == 3 {
                        path.addLine(to: end)
                    } else {
                        let pull: CGFloat = 0.58
                        let startControl = CGPoint(
                            x: start.x + (center.x - start.x) * pull,
                            y: start.y + (center.y - start.y) * pull
                        )
                        let endControl = CGPoint(
                            x: end.x + (center.x - end.x) * pull,
                            y: end.y + (center.y - end.y) * pull
                        )
                        path.addCurve(
                            to: end,
                            control1: startControl,
                            control2: endControl
                        )
                    }
                }
            }
    }

    private func point(angle: CGFloat, radius: CGFloat, center: CGPoint) -> CGPoint {
        CGPoint(
            x: center.x + radius * cos(angle),
            y: center.y + radius * sin(angle)
        )
    }

    private func midpoint(_ first: CGPoint, _ second: CGPoint) -> CGPoint {
        CGPoint(x: (first.x + second.x) / 2, y: (first.y + second.y) / 2)
    }

    private func sideDistance(_ first: Int, _ second: Int) -> Int {
        let distance = abs(first - second)
        return min(distance, 6 - distance)
    }

}

private struct HexagonShape: Shape {
    var rotation: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width / 2, rect.height / sqrt(3))
        var path = Path()

        for index in 0..<6 {
            let angle = CGFloat(index) * .pi / 3 - .pi / 2 + rotation
            let point = CGPoint(
                x: center.x + radius * cos(angle),
                y: center.y + radius * sin(angle)
            )
            index == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}

/// 過關彩帶：從上方飄下的小圓點（典雅色）
private struct ConfettiView: View {
    private struct Piece: Identifiable {
        let id = UUID()
        let x: CGFloat
        let size: CGFloat
        let delay: Double
        let duration: Double
        let color: Color
        let drift: CGFloat
    }

    @State private var fallen = false
    @State private var pieces: [Piece] = (0..<40).map { _ in
        Piece(x: .random(in: 0...1),
              size: .random(in: 5...9),
              delay: .random(in: 0...0.6),
              duration: .random(in: 1.6...2.6),
              color: GemSpinStyle.elegantOrbColors.randomElement() ?? .pink,
              drift: .random(in: -40...40))
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ForEach(pieces) { piece in
                    Circle()
                        .fill(piece.color)
                        .frame(width: piece.size, height: piece.size)
                        .position(x: piece.x * proxy.size.width + (fallen ? piece.drift : 0),
                                  y: fallen ? proxy.size.height + 20 : -20)
                        .animation(.easeIn(duration: piece.duration).delay(piece.delay), value: fallen)
                }
            }
        }
        .onAppear { fallen = true }
    }
}

