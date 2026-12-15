import SwiftUI
import UIKit

/// 三款遊戲的新手教學：右上角「？」打開的一整頁圖文說明。
/// 開著的時候遊戲暫停（倒數不會跑），按「完成」回到遊戲。
enum HelpTopic {
    case animal   // 動物拼拼
    case pop      // 動物消消
    case spin     // 動物轉轉
}

enum HowToPlay {
    /// 全螢幕的說明頁；onClose 由呼叫的人負責關掉這一頁並恢復遊戲
    static func page(_ topic: HelpTopic, onClose: @escaping () -> Void) -> UIViewController {
        let host = UIHostingController(rootView: HowToPlayView(topic: topic, onDone: onClose))
        host.modalPresentationStyle = .fullScreen
        host.view.backgroundColor = Theme.dynamic(Theme.backgroundPair)
        return host
    }
}

// MARK: - 內容

private enum HelpArt {
    case symbol(String)
    /// 動物消消：一排有底色的方塊
    case popRow([String])
    /// 動物轉轉：圓珠
    case spinPair([String])
    /// 動物拼拼：小盤面
    case board
    /// 動物轉轉：一圈動物
    case ring
}

private struct HelpSection: Identifiable {
    let id = UUID()
    let art: HelpArt
    let title: String
    let body: String
}

private struct HelpContent {
    let title: String
    let subtitle: String
    let hero: HelpArt
    let sections: [HelpSection]

    static func of(_ topic: HelpTopic) -> HelpContent {
        switch topic {
        case .animal:
            return HelpContent(
                title: L("動物拼拼"),
                subtitle: L("把板塊拼進方格，剛好填滿就過關"),
                hero: .board,
                sections: [
                    HelpSection(art: .board, title: L("目標"),
                                body: L("把上方的板塊全部放進下面的方格盤面，填滿就過關。")),
                    HelpSection(art: .symbol("hand.draw"), title: L("拖曳"),
                                body: L("按住板塊拖到盤面上，靠近空位會自動吸上去；放錯可以再拖回上方。")),
                    HelpSection(art: .symbol("arrow.clockwise"), title: L("旋轉（普通模式）"),
                                body: L("點一下板塊會順時針轉 90°，轉到合適的方向再放上去。簡單模式的方向固定，不能旋轉。")),
                    HelpSection(art: .symbol("lightbulb"), title: L("提示"),
                                body: L("卡住時按下方的 💡 提示，會標出部分板塊的正確位置。普通模式從第 1 關開始玩時，一次遊戲有 3 次免費提示、不加時間，每進到更大的方格（例如 5×5 → 6×6）多送 1 次；免費提示用完後可以看廣告拿提示。每關最多用 1 次，每玩 10 分鐘會問你要不要提示。選關時每關可以提示一次，普通模式會加上懲罰時間。")),
                    HelpSection(art: .symbol("flag"), title: L("放棄"),
                                body: L("按下方的 🏳 放棄會直接看答案。普通模式從第 1 關開始玩時，放棄就結束這次遊戲，不會進行下一關。")),
                    HelpSection(art: .symbol("trophy"), title: L("計時與排行榜"),
                                body: L("普通模式會計時，沒有時間上限；按「放棄」就結束這次遊戲。排行榜：全部通關的先比用了幾次提示（越少越前面），再比總時間；還沒全破的比過到第幾關。玩到一半可以回主畫面，下次接著玩。")),
                ])
        case .pop:
            return HelpContent(
                title: L("動物消消"),
                subtitle: L("交換動物，三隻排成一列就消除"),
                hero: .popRow(["AnimalCat", "AnimalCat", "AnimalCat"]),
                sections: [
                    HelpSection(art: .popRow(["AnimalDog", "AnimalDog", "AnimalDog"]), title: L("目標"),
                                body: L("交換相鄰的兩隻動物，讓三隻以上一樣的動物排成一直列或一橫排，就會消除。")),
                    HelpSection(art: .symbol("hand.point.up.left"), title: L("怎麼交換"),
                                body: L("在動物上往上、下、左、右滑一下，就會跟旁邊那隻交換。交換後沒有連成一排，會換回原位。")),
                    HelpSection(art: .popRow(["AnimalPanda", "AnimalFox", "AnimalRabbit"]), title: L("過關"),
                                body: L("每關要把 6 種動物各消除指定的數量，上方會顯示目標和進度，全部達標就進下一關。每一關都會換一批動物。")),
                    HelpSection(art: .symbol("magnifyingglass"), title: L("尋找"),
                                body: L("按下方的 🔍 尋找，會標出可以交換的位置。普通模式一局只能用 3 次（換關不會重置，按鈕上會標剩下幾次），簡單模式不限次數。")),
                    HelpSection(art: .symbol("sparkles"), title: L("特殊方塊"),
                                body: L("白色外框的方塊會輪流變換動物，點一下就會爆開，一次消除一大片。")),
                    HelpSection(art: .symbol("shuffle"), title: L("自動洗牌"),
                                body: L("盤面上沒有可以消除的組合時，會自動重新洗牌。")),
                    HelpSection(art: .symbol("timer"), title: L("時間"),
                                body: L("普通模式每關都有倒數，每次消除會加回一點時間；時間到這局就結束，分數會列入排行榜。簡單模式不限時。消除動畫、看說明、離開 App 時都不會倒數。")),
                ])
        case .spin:
            return HelpContent(
                title: L("動物轉轉"),
                subtitle: L("轉動圓環，兩隻一樣的動物靠在一起就消除"),
                hero: .ring,
                sections: [
                    HelpSection(art: .spinPair(["AnimalKoala", "AnimalKoala"]), title: L("目標"),
                                body: L("兩隻一樣的動物靠在一起就會消除，空出來的位置會補上新的動物；新補上的不會直接跟旁邊一樣，要靠轉動湊成一對。")),
                    HelpSection(art: .ring, title: L("轉動"),
                                body: L("亮起來的那一圈才能轉：按住那一圈沿著圓弧拖曳。每轉一次，會隨機換成另一圈。")),
                    HelpSection(art: .spinPair(["AnimalPig", "AnimalChick"]), title: L("過關"),
                                body: L("下方會顯示每種動物收集了幾隻。第 1 關每種收集 2 隻，之後每關多 1 隻，全部達標就進下一關。")),
                    HelpSection(art: .symbol("shuffle"), title: L("隨機"),
                                body: L("按下方的 🔀 隨機，場上的動物會全部重新排一次，相鄰的不會是同一種。普通模式一局只能用 3 次（換關不會重置，按鈕上會標剩下幾次），簡單模式不限次數。")),
                    HelpSection(art: .symbol("timer"), title: L("時間"),
                                body: L("普通模式每關都有倒數，每次消除會加回一點時間；時間到這局就結束，分數會列入排行榜。簡單模式不限時。消除動畫、看說明、離開 App 時都不會倒數。")),
                ])
        }
    }
}

// MARK: - 畫面

struct HowToPlayView: View {
    let topic: HelpTopic
    let onDone: () -> Void

    private let mint = Theme.color(Theme.accentPair)
    private let muted = Theme.color(Theme.mutedPair)
    private let surface = Theme.color(Theme.surfacePair)

    var body: some View {
        let content = HelpContent.of(topic)
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // 標題區
                    VStack(spacing: 10) {
                        HelpArtView(art: content.hero, size: 120)
                        Text(content.title).font(.title.weight(.bold))
                        Text(content.subtitle).font(.subheadline).foregroundStyle(muted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 18)

                    ForEach(Array(content.sections.enumerated()), id: \.element.id) { index, section in
                        HStack(alignment: .top, spacing: 14) {
                            HelpArtView(art: section.art, size: 64)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(verbatim: "\(index + 1). \(section.title)").font(.headline)
                                Text(section.body).font(.subheadline).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .background(surface, in: RoundedRectangle(cornerRadius: 16))
                    }

                    Button(action: onDone) {
                        Text(L("開始玩")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 8)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 28)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.color(Theme.backgroundPair))
            .navigationTitle(L("新手教學"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L("完成"), action: onDone).bold()
                }
            }
        }
        .tint(mint)
    }
}

/// 說明頁的小插圖：用 App 裡的動物頭貼與系統圖示畫，深淺色都看得清楚
private struct HelpArtView: View {
    let art: HelpArt
    let size: CGFloat

    private let mint = Theme.color(Theme.accentPair)
    private let board = Theme.color(Theme.boardPair)

    var body: some View {
        Group {
            switch art {
            case .symbol(let name):
                Image(systemName: name)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(mint)
                    .frame(width: size, height: size)
                    .background(mint.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.28))
            case .popRow(let names):
                // 跟動物消消一樣：淺色底的圓角方塊（圓角 3）
                let tile = size / CGFloat(max(names.count, 1)) - 2
                HStack(spacing: 2) {
                    ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                        Image(name).resizable().scaledToFit().padding(tile * 0.08)
                            .frame(width: tile, height: tile)
                            .background(Self.popColors[Self.colorIndex(of: name, in: names) % Self.popColors.count],
                                        in: RoundedRectangle(cornerRadius: 3))
                    }
                }
                .frame(width: size, height: size)
            case .spinPair(let names):
                HStack(spacing: -size * 0.08) {
                    ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                        orb(name, color: Self.spinColors[Self.colorIndex(of: name, in: names) % Self.spinColors.count],
                            diameter: size * 0.56)
                    }
                }
                .frame(width: size, height: size)
            case .board:
                miniBoard
            case .ring:
                ring
            }
        }
        .accessibilityHidden(true)
    }

    /// 3×3 小盤面，填了幾塊動物
    private var miniBoard: some View {
        let cell = size / 3 - 3
        let filled: [Int: (String, Color)] = [
            0: ("AnimalCat", Color(red: 0.98, green: 0.80, blue: 0.62)),
            1: ("AnimalCat", Color(red: 0.98, green: 0.80, blue: 0.62)),
            3: ("AnimalCat", Color(red: 0.98, green: 0.80, blue: 0.62)),
            4: ("AnimalPanda", Color(red: 0.78, green: 0.86, blue: 0.95)),
            5: ("AnimalPanda", Color(red: 0.78, green: 0.86, blue: 0.95)),
            8: ("AnimalFrog", Color(red: 0.80, green: 0.91, blue: 0.78)),
        ]
        return VStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { c in
                        let index = r * 3 + c
                        ZStack {
                            RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                                .foregroundStyle(.secondary)
                            if let piece = filled[index] {
                                RoundedRectangle(cornerRadius: 4).fill(piece.1)
                                Image(piece.0).resizable().scaledToFit().padding(cell * 0.1)
                            }
                        }
                        .frame(width: cell, height: cell)
                    }
                }
            }
        }
        .padding(4)
        .frame(width: size + 8, height: size + 8)
        .background(board, in: RoundedRectangle(cornerRadius: 10))
    }

    /// 一圈動物（中間一隻），外圈有轉動箭頭
    private var ring: some View {
        let names = ["AnimalCat", "AnimalDog", "AnimalKoala", "AnimalPig", "AnimalLion", "AnimalChick"]
        let orbSize = size * 0.28
        let radius = size * 0.34
        return ZStack {
            Circle().stroke(mint.opacity(0.5), lineWidth: size * 0.05)
                .frame(width: radius * 2, height: radius * 2)
            ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                let angle = Double(index) / Double(names.count) * 2 * .pi - .pi / 2
                orb(name, color: Self.spinColors[index % Self.spinColors.count], diameter: orbSize)
                    .offset(x: cos(angle) * radius, y: sin(angle) * radius)
            }
            orb("AnimalPanda", color: Self.spinColors[3], diameter: orbSize)
            Image(systemName: "arrow.clockwise")
                .font(.system(size: size * 0.14, weight: .bold))
                .foregroundStyle(mint)
                .offset(x: radius * 0.95, y: -radius * 0.95)
        }
        .frame(width: size, height: size)
    }

    private func orb(_ name: String, color: Color, diameter: CGFloat) -> some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [.white.opacity(0.9), color, color.opacity(0.62)],
                                         center: .topLeading, startRadius: 0, endRadius: diameter * 0.6))
            Image(name).resizable().scaledToFit().padding(diameter * 0.12)
        }
        .frame(width: diameter, height: diameter)
    }

    /// 同一種動物用同一個底色（依第一次出現的順序）
    private static func colorIndex(of name: String, in names: [String]) -> Int {
        var unique: [String] = []
        for item in names where !unique.contains(item) { unique.append(item) }
        return unique.firstIndex(of: name) ?? 0
    }

    // 跟遊戲裡一樣的典雅色
    private static let popColors: [Color] = [
        Color(red: 227 / 255, green: 51 / 255, blue: 51 / 255),
        Color(red: 28 / 255, green: 97 / 255, blue: 217 / 255),
        Color(red: 38 / 255, green: 158 / 255, blue: 64 / 255),
    ]
    // 跟動物轉轉遊戲裡一樣的高對比底色
    private static let spinColors: [Color] = [
        Color(red: 0.89, green: 0.20, blue: 0.20),
        Color(red: 0.11, green: 0.38, blue: 0.85),
        Color(red: 1.00, green: 0.78, blue: 0.00),
        Color(red: 0.15, green: 0.62, blue: 0.25),
        Color(red: 0.50, green: 0.24, blue: 0.82),
        Color(red: 0.00, green: 0.72, blue: 0.80),
    ]
}
