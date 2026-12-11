import Foundation
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let scenes = ["01-home", "02-animal-puzzle", "03-animal-pop", "04-animal-spin", "05-puzzle-large", "06-puzzle-easy", "07-before-start", "08-level-select", "09-history", "10-tutorial"]
let groups = [("iPhone-Duo-outer-1398x2034", "Outer · 1398 × 2034"),
              ("iPhone-Duo-inner-2007x2853", "Inner · 2007 × 2853")]
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func canvas(_ width: Int, _ height: Int) -> CGContext {
    let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                      bytesPerRow: width * 4, space: space,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.setFillColor(CGColor(red: 0.07, green: 0.10, blue: 0.16, alpha: 1))
    c.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return c
}
func label(_ text: String, x: Double, top: Double, size: Double, c: CGContext) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    (text as NSString).draw(at: CGPoint(x: x, y: Double(c.height) - top - size * 1.3), withAttributes: [
        .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: NSColor.white])
    NSGraphicsContext.restoreGraphicsState()
}
func draw(_ path: URL, x: Double, top: Double, width: Double, c: CGContext) {
    guard let source = CGImageSourceCreateWithURL(path as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fatalError("Missing \(path.path)") }
    let h = width * Double(image.height) / Double(image.width)
    c.interpolationQuality = .high
    c.draw(image, in: CGRect(x: x, y: Double(c.height) - top - h, width: width, height: h))
}
func save(_ c: CGContext, name: String) {
    let url = root.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, c.makeImage()!, nil)
    assert(CGImageDestinationFinalize(dest))
    print(url.path)
}
for language in ["zh-Hant", "en"] {
    let c = canvas(2512, 960)
    label(language == "en" ? "Animal Playground · iPhone Duo" : "動物遊樂園 · iPhone Duo", x: 36, top: 22, size: 30, c: c)
    label(language == "en" ? "English · native PNG · overview for review only" : "繁體中文 · 原生 PNG · 此總覽僅供挑圖", x: 36, top: 66, size: 16, c: c)
    let labels = language == "en" ? ["01 Playground home", "02 Animal Tiles", "03 Animal Pop", "04 Animal Spin", "05 Larger board", "06 Easy mode", "07 Before you start", "08 Level select", "09 History", "10 Tutorial"] : ["01 新版主畫面", "02 動物拼拼", "03 動物消消", "04 動物轉轉", "05 大盤面挑戰", "06 簡單模式", "07 開始前預覽", "08 關卡選擇", "09 我的紀錄", "10 獨立教學關"]
    for (row, group) in groups.enumerated() {
        let top = 110.0 + Double(row) * 420
        label(group.1, x: 36, top: top, size: 20, c: c)
        for (col, scene) in scenes.enumerated() {
            let x = 36.0 + Double(col) * 244
            draw(root.appendingPathComponent("\(language)/\(group.0)/\(scene).png"), x: x, top: top + 36, width: 220, c: c)
            label(labels[col], x: x, top: top + 365, size: 14, c: c)
        }
    }
    save(c, name: "overview-\(language).png")
}
let preview = canvas(1000, 800)
label("動物遊樂園 / Animal Playground · iPhone Duo", x: 36, top: 18, size: 28, c: preview)
for (col, group) in groups.enumerated() {
    let x = 36.0 + Double(col) * 486
    label(group.1, x: x, top: 72, size: 18, c: preview)
    draw(root.appendingPathComponent("zh-Hant/\(group.0)/01-home.png"), x: x, top: 115, width: 440, c: preview)
}
save(preview, name: "preview.png")
