import SwiftUI
import UIKit

/// 外層 App（動物拼拼）遊戲畫面左上角的「☰ 主畫面」按鈕外觀，嵌入的遊戲照這個畫，看起來才一致。
/// 規格跟動物拼拼的 ButtonNode 一樣：74×28、圓角 8.4、1pt 外框、PingFang Semibold 13，淺色／深色各一組。
public enum HomeMenuButtonStyle {
    public static let size = CGSize(width: 74, height: 28)
    /// 右上角「？」（新手教學）按鈕的大小，外觀跟「☰ 主畫面」一樣
    public static let helpSize = CGSize(width: 32, height: 28)
    public static let cornerRadius: CGFloat = 8.4
    /// 距離安全區域左邊、上緣（中心點）的位置
    public static let leadingInset: CGFloat = 18
    public static let centerFromTop: CGFloat = 22

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a)
    }

    public static let fill = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.25, alpha: 1) : rgb(226, 231, 240) }
    public static let border = UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.18) : UIColor(white: 0, alpha: 0.12) }
    public static let text = UIColor { $0.userInterfaceStyle == .dark ? .white : rgb(17, 24, 39) }

    /// 簡體中文用 PingFang SC，其他用 PingFang TC（跟動物拼拼一樣）
    public static var font: UIFont {
        let language = Bundle.main.preferredLocalizations.first ?? ""
        let simplified = language.hasPrefix("zh-Hans") || language == "zh-CN" || language == "zh-SG"
        return UIFont(name: simplified ? "PingFangSC-Semibold" : "PingFangTC-Semibold", size: 13)
            ?? .systemFont(ofSize: 13, weight: .semibold)
    }
}

/// UIKit 版
public final class HomeMenuButton: UIButton {
    public init(title: String, action: @escaping () -> Void) {
        super.init(frame: CGRect(origin: .zero, size: HomeMenuButtonStyle.size))
        setTitle(title, for: .normal)
        titleLabel?.font = HomeMenuButtonStyle.font
        setTitleColor(HomeMenuButtonStyle.text, for: .normal)
        backgroundColor = HomeMenuButtonStyle.fill
        layer.cornerRadius = HomeMenuButtonStyle.cornerRadius
        layer.borderWidth = 1
        accessibilityLabel = title.replacingOccurrences(of: "☰", with: "").trimmingCharacters(in: .whitespaces)
        // 按鈕本身不決定大小，由放的地方用 constraint 給（主畫面 74×28、教學 32×28）
        addAction(UIAction { _ in action() }, for: .touchUpInside)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (button: HomeMenuButton, _: UITraitCollection) in
            button.updateBorder()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        updateBorder()
    }

    /// layer 的顏色不會自動跟著淺色／深色換，要自己更新
    private func updateBorder() {
        layer.borderColor = HomeMenuButtonStyle.border.resolvedColor(with: traitCollection).cgColor
    }

    public override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.06) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.94, y: 0.94) : .identity
            }
        }
    }
}

/// SwiftUI 版（當 Button 的 label 用）
public struct HomeMenuButtonLabel: View {
    private let title: String
    private let width: CGFloat

    public init(_ title: String, width: CGFloat = HomeMenuButtonStyle.size.width) {
        self.title = title
        self.width = width
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HomeMenuButtonStyle.cornerRadius)
        Text(verbatim: title)
            .font(Font(HomeMenuButtonStyle.font))
            .foregroundStyle(Color(uiColor: HomeMenuButtonStyle.text))
            .frame(width: width, height: HomeMenuButtonStyle.size.height)
            .background(shape.fill(Color(uiColor: HomeMenuButtonStyle.fill)))
            .overlay(shape.stroke(Color(uiColor: HomeMenuButtonStyle.border), lineWidth: 1))
            .contentShape(shape)
    }
}
