import Foundation

// 多國語言：原文是繁體中文，翻譯在 Localizable.xcstrings（繁中、簡中、英文）。
// SpriteKit 的文字不會自動翻譯，所以畫面上的文字都要經過 L()。

/// 翻譯文字
func L(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
}

/// 有參數的翻譯：key 裡整數用 %lld、文字用 %@（翻譯可用 %1$lld、%2$@ 調整順序）
func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: arguments)
}

/// 字型：簡體中文用 PingFang SC，其他用 PingFang TC
enum AppFont {
    private static let isSimplifiedChinese: Bool = {
        let language = Bundle.main.preferredLocalizations.first ?? ""
        return language.hasPrefix("zh-Hans") || language == "zh-CN" || language == "zh-SG"
    }()

    static var regular: String { isSimplifiedChinese ? "PingFangSC-Regular" : "PingFangTC-Regular" }
    static var semibold: String { isSimplifiedChinese ? "PingFangSC-Semibold" : "PingFangTC-Semibold" }
}
