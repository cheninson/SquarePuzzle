import Foundation
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let scenes = ["01-home", "02-animal-puzzle", "03-animal-pop", "04-animal-spin", "05-puzzle-large", "06-puzzle-easy", "07-before-start", "08-level-select", "09-history", "10-tutorial"]
let groups = [("iPhone-medium-1206x2622", "iPhone · 1206 × 2622", 502.0),
              ("iPhone-large-1320x2868", "iPhone · 1320 × 2868", 504.0),
              ("iPad-13-inch-2064x2752", "iPad 13-inch · 2064 × 2752", 307.0)]
let width = 52 + scenes.count * 252, height = 1800
let space = CGColorSpace(name: CGColorSpace.sRGB)!
for language in ["zh-Hant", "en"] {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: width * 4, space: space,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(CGColor(red: 0.07, green: 0.10, blue: 0.16, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    func text(_ content: String, x: Double, top: Double, size: Double, color: NSColor = .white) {
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color]
        (content as NSString).draw(at: CGPoint(x: x, y: Double(height) - top - size * 1.3), withAttributes: attributes)
    }
    text(language == "zh-Hant" ? "動物遊樂園 · App Store 截圖" : "Animal Playground · App Store screenshots", x: 36, top: 24, size: 30)
    text(language == "zh-Hant" ? "繁體中文 · 原生尺寸 PNG · 此總覽僅供挑圖" : "English · native PNG · contact sheet for review only", x: 36, top: 67, size: 16, color: .lightGray)
    var top = 112.0
    for (folder, title, imageHeight) in groups {
        text(title, x: 36, top: top, size: 20, color: NSColor(red: 0.52, green: 0.87, blue: 0.77, alpha: 1))
        top += 38
        for (index, scene) in scenes.enumerated() {
            let url = root.appendingPathComponent(language).appendingPathComponent(folder).appendingPathComponent(scene + ".png")
            if folder.hasPrefix("iPhone-large"), ["03-animal-pop", "04-animal-spin"].contains(scene) {
                text(language == "zh-Hant" ? "此尺寸未收錄" : "Not included at this size", x: 36.0 + Double(index) * 252, top: top + 30, size: 15, color: .lightGray)
                continue
            }
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fatalError("Missing \(url.path)") }
            let x = 36.0 + Double(index) * 252
            let drawnHeight = 232 * Double(image.height) / Double(image.width)
            let rect = CGRect(x: x, y: Double(height) - top - drawnHeight, width: 232, height: drawnHeight)
            context.interpolationQuality = .high
            context.draw(image, in: rect)
            let labels = language == "zh-Hant" ? ["01 新版主畫面", "02 動物拼拼", "03 動物消消", "04 動物轉轉", "05 大盤面挑戰", "06 簡單模式", "07 開局板塊卡片", "08 關卡選擇", "09 我的紀錄", "10 獨立教學關"] : ["01 Playground home", "02 Animal Tiles", "03 Animal Pop", "04 Animal Spin", "05 Larger board", "06 Easy mode", "07 Opening card", "08 Level select", "09 History", "10 Tutorial"]
            text(labels[index], x: x, top: top + imageHeight + 8, size: 15, color: .lightGray)
        }
        top += imageHeight + 52
    }
    NSGraphicsContext.restoreGraphicsState()
    let destination = root.appendingPathComponent("overview-" + language + ".png")
    let output = CGImageDestinationCreateWithURL(destination as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(output, context.makeImage()!, nil)
    assert(CGImageDestinationFinalize(output))
    print(destination.path)
}

// A compact preview pairs the native iPhone and iPad gameplay captures.
do {
    let w = 1000, h = 860
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.setFillColor(CGColor(red: 0.07, green: 0.10, blue: 0.16, alpha: 1))
    c.fill(CGRect(x: 0, y: 0, width: w, height: h))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    func label(_ text: String, x: Double, top: Double, size: Double) {
        (text as NSString).draw(at: CGPoint(x: x, y: Double(h) - top - size * 1.3), withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: NSColor.white])
    }
    label("動物遊樂園 / Animal Playground", x: 40, top: 24, size: 28)
    label("iPhone · 1206 × 2622", x: 40, top: 85, size: 18)
    label("iPad 13-inch · 2064 × 2752", x: 440, top: 85, size: 18)
    for (folder, x, imageWidth) in [("iPhone-medium-1206x2622", 40.0, 300.0),
                                     ("iPad-13-inch-2064x2752", 440.0, 500.0)] {
        let url = root.appendingPathComponent("zh-Hant").appendingPathComponent(folder).appendingPathComponent("02-animal-puzzle.png")
        let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        let imageHeight = imageWidth * Double(image.height) / Double(image.width)
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: x, y: Double(h) - 130 - imageHeight, width: imageWidth, height: imageHeight))
    }
    NSGraphicsContext.restoreGraphicsState()
    let url = root.appendingPathComponent("preview.png")
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, c.makeImage()!, nil)
    assert(CGImageDestinationFinalize(dest))
    print(url.path)
}
