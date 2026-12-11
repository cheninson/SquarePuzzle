import SwiftUI
import UIKit

/// 外觀設定：跟隨系統（預設）、淺色、深色
enum AppearanceSetting: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "SquarePuzzle.appearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L("跟隨系統")
        case .light: return L("淺色")
        case .dark: return L("深色")
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }

    static var current: AppearanceSetting {
        get { AppearanceSetting(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storageKey) }
    }

    /// 套用到所有視窗：遊戲畫面、設定頁、排行榜、系統元件都會一起換
    static func applyToWindows() {
        let style = current.interfaceStyle
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}

/// App 的配色。每種顏色都有淺色、深色兩個版本。
/// - SpriteKit 畫面用 `Theme.xxx`：依目前外觀（`Theme.isDark`）直接給出顏色，切換外觀時重畫。
/// - SwiftUI／UIKit 用 `Theme.dynamic(.xxx)`：系統會自動依外觀換色。
enum Theme {
    /// 目前實際外觀（ContentView 依視窗外觀更新）
    static var isDark = true

    struct Pair {
        let light: UIColor
        let dark: UIColor
    }

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a)
    }

    // MARK: 色票
    static let backgroundPair = Pair(light: rgb(244, 246, 250), dark: rgb(17, 24, 39))
    static let surfacePair = Pair(light: rgb(255, 255, 255), dark: rgb(27, 37, 55))
    static let accentPair = Pair(light: rgb(28, 140, 112), dark: rgb(132, 222, 197))        // 薄荷綠
    static let onAccentPair = Pair(light: .white, dark: rgb(17, 24, 39))                     // 薄荷綠上的文字
    static let mutedPair = Pair(light: rgb(96, 108, 128), dark: rgb(155, 168, 190))
    static let textPair = Pair(light: rgb(17, 24, 39), dark: .white)
    static let secondaryButtonPair = Pair(light: rgb(226, 231, 240), dark: UIColor(white: 0.25, alpha: 1))
    static let lockedButtonPair = Pair(light: rgb(214, 219, 228), dark: UIColor(white: 0.22, alpha: 1))
    static let boardPair = Pair(light: rgb(226, 232, 242), dark: UIColor(red: 0.13, green: 0.15, blue: 0.26, alpha: 1))
    static let gridLinePair = Pair(light: UIColor(white: 0, alpha: 0.18), dark: UIColor(white: 1, alpha: 0.3))
    static let dimPair = Pair(light: UIColor(white: 1, alpha: 0.72), dark: UIColor(white: 0, alpha: 0.6))
    static let highlightPair = Pair(light: rgb(176, 120, 10), dark: UIColor(red: 1, green: 0.85, blue: 0.45, alpha: 1))
    static let panelPair = Pair(light: UIColor(white: 1, alpha: 0.97), dark: UIColor(red: 0.16, green: 0.20, blue: 0.38, alpha: 0.97))
    static let ghostPair = Pair(light: UIColor(white: 0, alpha: 0.55), dark: UIColor(white: 1, alpha: 0.8))
    static let borderPair = Pair(light: UIColor(white: 0, alpha: 0.12), dark: UIColor(white: 1, alpha: 0.18))
    static let subtleBorderPair = Pair(light: UIColor(white: 0, alpha: 0.07), dark: UIColor(white: 1, alpha: 0.06))
    static let lockedEdgePair = Pair(light: UIColor(white: 0, alpha: 0.25), dark: UIColor(white: 1, alpha: 0.35))
    static let glowPair = Pair(light: rgb(196, 232, 222, 0.9), dark: UIColor(red: 0.14, green: 0.24, blue: 0.30, alpha: 0.8))

    private static func pick(_ pair: Pair) -> UIColor { isDark ? pair.dark : pair.light }

    // MARK: SpriteKit 用（目前外觀的顏色）
    static var background: UIColor { pick(backgroundPair) }
    static var surface: UIColor { pick(surfacePair) }
    static var accent: UIColor { pick(accentPair) }
    static var onAccent: UIColor { pick(onAccentPair) }
    static var muted: UIColor { pick(mutedPair) }
    static var text: UIColor { pick(textPair) }
    static var secondaryButton: UIColor { pick(secondaryButtonPair) }
    static var lockedButton: UIColor { pick(lockedButtonPair) }
    static var board: UIColor { pick(boardPair) }
    static var gridLine: UIColor { pick(gridLinePair) }
    static var dim: UIColor { pick(dimPair) }
    static var highlight: UIColor { pick(highlightPair) }
    static var panel: UIColor { pick(panelPair) }
    static var ghost: UIColor { pick(ghostPair) }
    static var border: UIColor { pick(borderPair) }
    static var subtleBorder: UIColor { pick(subtleBorderPair) }
    static var lockedEdge: UIColor { pick(lockedEdgePair) }
    static var glow: UIColor { pick(glowPair) }

    // MARK: SwiftUI／UIKit 用（系統自動換色）
    static func dynamic(_ pair: Pair) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? pair.dark : pair.light }
    }

    static func color(_ pair: Pair) -> Color { Color(uiColor: dynamic(pair)) }

    /// 依底色亮度選文字顏色：亮的底配深色字、暗的底配白字（透明底用一般文字色）
    static func readableText(on fill: UIColor) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard fill.getRed(&r, green: &g, blue: &b, alpha: &a), a > 0.3 else { return text }
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance > 0.62 ? textPair.light : .white
    }
}
