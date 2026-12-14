import SwiftUI
import UIKit

/// 寶石旋轉的配色。
/// - 原本（打發時間）：深色介面、鮮豔珠子
/// - 典雅（動物拼拼）：跟著 App 的淺色／深色，底色與動物拼拼一致，珠子用低彩度的典雅色
enum GemSpinStyle {
    /// 建立畫面前由入口設定
    static var elegant = false

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> UIColor {
        UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a)
    }

    private static func pair(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    /// 背景漸層（典雅版跟動物消消一樣是單色）
    static var backgroundColors: [Color] {
        elegant
            ? [background, background]
            : [Color(red: 0.025, green: 0.035, blue: 0.075), Color(red: 0.08, green: 0.035, blue: 0.12)]
    }

    // MARK: 典雅版：跟動物消消（Match3 的典雅配色）同一組顏色
    static var background: Color { pair(rgb(244, 246, 250), rgb(17, 24, 39)) }
    static var surface: Color { pair(.white, rgb(27, 37, 55)) }
    static var text: Color { pair(rgb(17, 24, 39), rgb(236, 238, 242)) }
    static var secondaryText: Color { pair(rgb(96, 108, 128), rgb(155, 168, 190)) }
    static var track: Color { pair(rgb(226, 231, 240), rgb(255, 255, 255, 0.12)) }

    /// 文字、圖示的基本色（再用 opacity 調深淺）
    static var ink: Color {
        elegant ? pair(rgb(31, 36, 48), rgb(236, 238, 242)) : .white
    }

    /// 連線提示文字
    static var highlight: Color {
        elegant ? pair(rgb(150, 108, 34), rgb(226, 196, 128)) : .yellow
    }

    /// 倒數條
    static var timer: Color {
        elegant ? pair(rgb(28, 140, 112), rgb(132, 222, 197)) : .cyan
    }

    /// 薄荷綠底上的文字（「隨機」次數標籤，跟動物消消的尋找一樣）
    static var onAccent: Color { pair(.white, rgb(17, 24, 39)) }

    /// 倒數快結束
    static var timerWarning: Color {
        elegant ? pair(rgb(170, 72, 68), rgb(228, 132, 120)) : .red
    }

    /// 動物版的珠子底色：高對比、色相分得很開，一眼就分得出來。
    /// 前 10 種是動物轉轉實際用到的（每局 10 種動物），後 5 種只在動物數量超過 10 時才會出現。
    static let elegantOrbColors: [Color] = [
        Color(red: 0.89, green: 0.20, blue: 0.20),   // 紅
        Color(red: 0.11, green: 0.38, blue: 0.85),   // 藍
        Color(red: 1.00, green: 0.78, blue: 0.00),   // 黃
        Color(red: 0.15, green: 0.62, blue: 0.25),   // 綠
        Color(red: 1.00, green: 0.50, blue: 0.00),   // 橘
        Color(red: 0.50, green: 0.24, blue: 0.82),   // 紫
        Color(red: 0.00, green: 0.72, blue: 0.80),   // 青
        Color(red: 0.93, green: 0.27, blue: 0.62),   // 桃紅
        Color(red: 0.45, green: 0.27, blue: 0.12),   // 咖啡
        Color(red: 0.20, green: 0.23, blue: 0.29),   // 墨黑
        Color(red: 0.62, green: 0.82, blue: 0.10),   // 萊姆
        Color(red: 0.05, green: 0.15, blue: 0.45),   // 海軍藍
        Color(red: 1.00, green: 0.62, blue: 0.55),   // 珊瑚
        Color(red: 0.72, green: 0.62, blue: 0.92),   // 薰衣草
        Color(red: 0.62, green: 0.64, blue: 0.68),   // 灰
    ]
}
