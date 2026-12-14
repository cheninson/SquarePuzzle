import UIKit

/// Match3 的配色。
/// - 原本（打發時間）：淺色介面，顏色全部寫成固定值，不跟著系統（或平台）的深色模式變。
/// - 典雅（動物拼拼，`elegant = true`）：淺色／深色跟著 App 外觀，底色與動物拼拼一致，強調色用低彩度的典雅色。
enum Palette {
    /// 建立畫面前由入口設定
    static var elegant = false

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a)
    }

    /// 淺色／深色兩個版本，系統自動換
    private static func pair(_ light: UIColor, _ dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }

    /// 畫面要固定淺色（原本），還是跟著 App（典雅）
    static var interfaceStyle: UIUserInterfaceStyle { elegant ? .unspecified : .light }

    /// 畫面底色
    static var background: UIColor {
        elegant ? pair(rgb(244, 246, 250), rgb(17, 24, 39)) : UIColor(red: 0.95, green: 0.95, blue: 0.97, alpha: 1)
    }
    /// 卡片、按鈕的底
    static var surface: UIColor {
        elegant ? pair(.white, rgb(27, 37, 55)) : .white
    }
    /// 棋盤的底：典雅版深色模式也維持淺色（方塊底色、消除動畫才不會怪），只有外面背景變深
    static var boardSurface: UIColor { .white }
    /// 主要文字、圖示
    static var text: UIColor {
        elegant ? pair(rgb(17, 24, 39), rgb(236, 238, 242)) : UIColor(red: 0.11, green: 0.11, blue: 0.13, alpha: 1)
    }
    /// 次要文字
    static var secondaryText: UIColor {
        elegant ? pair(rgb(96, 108, 128), rgb(155, 168, 190)) : UIColor(red: 0.36, green: 0.37, blue: 0.42, alpha: 1)
    }
    /// 按鈕外框（用在 layer 上，典雅版用深淺兩種外觀都看得到的中性灰）
    static var border: UIColor {
        elegant ? UIColor(white: 0.5, alpha: 0.28) : UIColor(red: 0.82, green: 0.82, blue: 0.84, alpha: 1)
    }
    /// 進度條的底
    static var track: UIColor {
        elegant ? pair(rgb(226, 231, 240), rgb(255, 255, 255, 0.12)) : UIColor(red: 0.90, green: 0.90, blue: 0.92, alpha: 1)
    }
    /// 主要按鈕（Start）
    static var primary: UIColor {
        elegant ? pair(rgb(196, 164, 98), rgb(214, 186, 120)) : UIColor(red: 1.00, green: 0.80, blue: 0.00, alpha: 1)
    }
    /// 強調色（Restart、分數）。典雅版：跟動物拼拼一樣的薄荷綠
    static var accentPurple: UIColor {
        elegant ? pair(rgb(28, 140, 112), rgb(132, 222, 197)) : UIColor(red: 0.50, green: 0.22, blue: 0.78, alpha: 1)
    }
    /// 強調色（Settings 的 Back、開關）。典雅版：乾燥玫瑰
    static var accentPink: UIColor {
        elegant ? pair(rgb(168, 92, 104), rgb(214, 150, 160)) : UIColor(red: 0.84, green: 0.15, blue: 0.40, alpha: 1)
    }
    /// 強調色按鈕上的文字
    static var onAccent: UIColor {
        elegant ? pair(.white, rgb(17, 24, 39)) : .white
    }
    /// 倒數條（一般／快結束）
    static var progress: UIColor {
        elegant ? pair(rgb(28, 140, 112), rgb(132, 222, 197)) : .systemGreen
    }
    static var progressWarning: UIColor {
        elegant ? pair(rgb(170, 72, 68), rgb(228, 132, 120)) : .systemRed
    }
}
