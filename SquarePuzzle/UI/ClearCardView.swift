import SwiftUI
import UIKit

/// 動物拼拼的過關卡片：跟動物消消、動物轉轉一樣的樣式（遮罩＋圓角卡片＋彩帶），
/// 下面放選項按鈕（下一關、回主畫面…）取代原本的 alert。
struct ClearCardAction: Identifiable {
    enum Kind { case primary, secondary, cancel }
    let id = UUID()
    let title: String
    let kind: Kind
    let handler: () -> Void
}

enum ClearCard {
    /// 疊在遊戲畫面上（背景透明、淡入）；onChoose 由呼叫的人負責關掉卡片再執行選項
    /// autoContinue：不顯示按鈕，點一下或 3 秒後自動執行第一個選項（例如直接進下一關，跟其他兩款一樣）
    static func make(icon: String, caption: String, title: String, lines: [String], animals: [String],
                     celebrate: Bool, actions: [ClearCardAction], autoContinue: Bool = false,
                     onChoose: @escaping (ClearCardAction) -> Void) -> UIViewController {
        let view = ClearCardView(icon: icon, caption: caption, title: title, lines: lines, animals: animals,
                                 celebrate: celebrate, actions: actions, autoContinue: autoContinue,
                                 onChoose: onChoose)
        let host = UIHostingController(rootView: view)
        host.view.backgroundColor = .clear
        host.modalPresentationStyle = .overFullScreen
        host.modalTransitionStyle = .crossDissolve
        return host
    }
}

private struct ClearCardView: View {
    let icon: String
    let caption: String
    let title: String
    let lines: [String]
    let animals: [String]
    let celebrate: Bool
    let actions: [ClearCardAction]
    let autoContinue: Bool
    let onChoose: (ClearCardAction) -> Void

    @State private var chosen = false
    @State private var appeared = false

    private let mint = Theme.color(Theme.accentPair)
    private let onMint = Theme.color(Theme.onAccentPair)
    private let surface = Theme.color(Theme.surfacePair)
    private let text = Theme.color(Theme.textPair)
    private let muted = Theme.color(Theme.mutedPair)
    private let border = Theme.color(Theme.borderPair)

    var body: some View {
        ZStack {
            Color.black.opacity(0.28).ignoresSafeArea()
            if celebrate {
                ClearConfettiView().ignoresSafeArea().allowsHitTesting(false)
            }
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 40))
                    .foregroundStyle(mint)
                VStack(spacing: 4) {
                    Text(verbatim: caption)
                        .font(.system(size: 12, weight: .medium))
                        .tracking(2)
                        .foregroundStyle(muted)
                    Text(verbatim: title)
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(text)
                }
                if !animals.isEmpty {
                    // 這關的動物：每排最多 5 隻（跟動物消消、動物轉轉的過關卡片一樣）
                    let columns = min(5, animals.count)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 6), count: columns), spacing: 6) {
                        ForEach(animals, id: \.self) { name in
                            Image(name).resizable().scaledToFit()
                                .frame(width: 32, height: 32)
                        }
                    }
                    .frame(width: CGFloat(columns) * 32 + CGFloat(columns - 1) * 6)
                    .padding(.vertical, 6)
                }
                if !lines.isEmpty {
                    VStack(spacing: 4) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            Text(verbatim: line)
                                .font(.subheadline)
                                .foregroundStyle(muted)
                                .multilineTextAlignment(.center)
                        }
                    }
                }
                if !autoContinue {   // 自動繼續（點一下或 3 秒）時不顯示按鈕、也不顯示提示文字
                    VStack(spacing: 8) {
                        ForEach(actions) { action in
                            button(action)
                        }
                    }
                    .padding(.top, 10)
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 26)
            .padding(.bottom, 20)
            .frame(maxWidth: 320)
            .background(surface, in: RoundedRectangle(cornerRadius: 26))   // 不加陰影，邊緣清楚
            .padding(.horizontal, 32)
            .scaleEffect(appeared ? 1 : 0.88)
            .onAppear {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.72)) { appeared = true }
                if autoContinue {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { continueAutomatically() }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if autoContinue { continueAutomatically() }
        }
    }

    /// 自動繼續：執行第一個選項（只會執行一次）
    private func continueAutomatically() {
        guard !chosen, let action = actions.first else { return }
        chosen = true
        onChoose(action)
    }

    @ViewBuilder
    private func button(_ action: ClearCardAction) -> some View {
        let label = Text(verbatim: action.title)
            .font(.headline)
            .frame(maxWidth: .infinity)
            .frame(height: action.kind == .cancel ? 36 : 46)
        Button {
            guard !chosen else { return }   // 避免連按
            chosen = true
            onChoose(action)
        } label: {
            switch action.kind {
            case .primary:
                label.foregroundStyle(onMint)
                    .background(mint, in: RoundedRectangle(cornerRadius: 14))
            case .secondary:
                label.foregroundStyle(text)
                    .background(surface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(border, lineWidth: 1))
            case .cancel:
                label.foregroundStyle(muted)
            }
        }
        .buttonStyle(.plain)
    }
}

/// 過關彩帶：從上方飄下的小圓點（跟動物轉轉一樣的高對比色）
private struct ClearConfettiView: View {
    private struct Piece: Identifiable {
        let id = UUID()
        let x: CGFloat
        let size: CGFloat
        let delay: Double
        let duration: Double
        let color: Color
        let drift: CGFloat
    }

    private static let colors: [Color] = [
        Color(red: 0.89, green: 0.20, blue: 0.20), Color(red: 0.11, green: 0.38, blue: 0.85),
        Color(red: 1.00, green: 0.78, blue: 0.00), Color(red: 0.15, green: 0.62, blue: 0.25),
        Color(red: 0.50, green: 0.24, blue: 0.82), Color(red: 0.00, green: 0.72, blue: 0.80),
    ]

    @State private var fallen = false
    @State private var pieces: [Piece] = (0..<40).map { _ in
        Piece(x: .random(in: 0...1), size: .random(in: 5...9), delay: .random(in: 0...0.6),
              duration: .random(in: 1.6...2.6), color: ClearConfettiView.colors.randomElement() ?? .pink,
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
