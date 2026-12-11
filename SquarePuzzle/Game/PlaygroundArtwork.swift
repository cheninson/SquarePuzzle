import SpriteKit
import UIKit

/// Home-only artwork: three distinct play patterns share the same soft toy finish.
enum PlaygroundArtwork {
    static func backdrop(size: CGSize) -> SKSpriteNode {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let canvas = CGSize(width: 256, height: 512)
        let image = UIGraphicsImageRenderer(size: canvas, format: format).image { renderer in
            let context = renderer.cgContext
            Theme.background.setFill()
            context.fill(CGRect(origin: .zero, size: canvas))
            for (center, color) in [
                (CGPoint(x: 55, y: 130), Game.puzzle.accent),
                (CGPoint(x: 230, y: 240), Game.spin.accent),
                (CGPoint(x: 55, y: 420), Game.pop.accent),
            ] {
                let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                          colors: [color.withAlphaComponent(Theme.isDark ? 0.07 : 0.10).cgColor,
                                                   color.withAlphaComponent(0).cgColor] as CFArray,
                                          locations: [0, 1])!
                context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                           endCenter: center, endRadius: 180, options: [])
            }
        }
        let node = SKSpriteNode(texture: SKTexture(image: image), size: size)
        node.position = CGPoint(x: size.width / 2, y: size.height / 2)
        node.zPosition = -10
        return node
    }

    enum Game: Int, CaseIterable {
        case puzzle, pop, spin

        var accent: UIColor {
            switch self {
            case .puzzle: return UIColor(red: 0.49, green: 0.83, blue: 0.72, alpha: 1)
            case .pop: return UIColor(red: 1, green: 0.69, blue: 0.54, alpha: 1)
            case .spin: return UIColor(red: 0.74, green: 0.69, blue: 0.96, alpha: 1)
            }
        }

        var ink: UIColor {
            switch self {
            case .puzzle: return UIColor(red: 0.12, green: 0.39, blue: 0.32, alpha: 1)
            case .pop: return UIColor(red: 0.55, green: 0.28, blue: 0.19, alpha: 1)
            case .spin: return UIColor(red: 0.35, green: 0.29, blue: 0.57, alpha: 1)
            }
        }
    }

    static let logoTexture: SKTexture = {
        let texture = SKTexture(imageNamed: "PlaygroundLogo")
        texture.filteringMode = .linear
        texture.usesMipmaps = true
        return texture
    }()

    private static let illustrations: [Game: SKTexture] = Dictionary(uniqueKeysWithValues: Game.allCases.map {
        ($0, SKTexture(image: illustration($0)))
    })

    static func label(_ text: String, size: CGFloat, color: UIColor, width: CGFloat,
                      bold: Bool = false) -> SKLabelNode {
        let node = SKLabelNode(fontNamed: bold ? AppFont.semibold : AppFont.regular)
        node.text = text
        node.fontSize = size
        node.fontColor = color
        node.verticalAlignmentMode = .center
        node.horizontalAlignmentMode = .left
        if node.frame.width > width { node.fontSize *= width / node.frame.width }
        return node
    }

    static func gameButton(size: CGSize, title: String, detail: String, status: String?, game: Game,
                           action: @escaping () -> Void) -> ButtonNode {
        let button = ButtonNode(size: size, title: "", fill: .clear, action: action)
        button.removeAllChildren()
        let radius: CGFloat = 23
        let shadow = SKShapeNode(rectOf: size, cornerRadius: radius)
        shadow.fillColor = UIColor.black.withAlphaComponent(Theme.isDark ? 0.18 : 0.055)
        shadow.strokeColor = .clear
        shadow.position.y = -4
        shadow.zPosition = -2
        button.addChild(shadow)

        let surface = SKShapeNode(rectOf: size, cornerRadius: radius)
        surface.fillColor = Theme.surface.blended(with: game.accent, amount: Theme.isDark ? 0.10 : 0.14)
        surface.strokeColor = game.accent.withAlphaComponent(Theme.isDark ? 0.25 : 0.42)
        surface.lineWidth = 1
        surface.zPosition = -1
        button.addChild(surface)

        let artSide = min(size.height * 0.95, 100)
        let art = SKSpriteNode(texture: illustrations[game], size: CGSize(width: artSide, height: artSide))
        art.position = CGPoint(x: -size.width / 2 + artSide / 2 + 9, y: 1)
        button.addChild(art)

        let textX = -size.width / 2 + artSide + 16
        let textWidth = size.width / 2 - textX - 48
        let heading = label(title, size: min(21, size.height * 0.235), color: Theme.text,
                            width: textWidth, bold: true)
        heading.position = CGPoint(x: textX, y: size.height * (status == nil ? 0.12 : 0.22))
        button.addChild(heading)
        let caption = label(detail, size: min(12, size.height * 0.14),
                            color: Theme.muted, width: textWidth)
        caption.position = CGPoint(x: textX, y: status == nil ? -size.height * 0.18 : 0)
        button.addChild(caption)
        if let status {
            let progress = label(status, size: min(11, size.height * 0.125),
                                 color: Theme.isDark ? game.accent : game.ink, width: textWidth)
            progress.position = CGPoint(x: textX, y: -size.height * 0.23)
            button.addChild(progress)
        }

        let disc = SKShapeNode(circleOfRadius: 15)
        disc.fillColor = game.accent
        disc.strokeColor = .clear
        disc.position.x = size.width / 2 - 29
        disc.zPosition = 1
        button.addChild(disc)
        let arrowPath = CGMutablePath()
        arrowPath.move(to: CGPoint(x: -6, y: 0))
        arrowPath.addLine(to: CGPoint(x: 6, y: 0))
        arrowPath.move(to: CGPoint(x: 1, y: 5))
        arrowPath.addLine(to: CGPoint(x: 6, y: 0))
        arrowPath.addLine(to: CGPoint(x: 1, y: -5))
        let arrow = SKShapeNode(path: arrowPath)
        arrow.strokeColor = game.ink
        arrow.lineWidth = 2.2
        arrow.lineCap = .round
        arrow.lineJoin = .round
        arrow.position = disc.position
        arrow.zPosition = 2
        button.addChild(arrow)
        button.isAccessibilityElement = true
        button.accessibilityLabel = [title, detail, status].compactMap { $0 }.joined(separator: ", ")
        button.accessibilityTraits = .button
        return button
    }

    static func utilityButton(size: CGSize, title: String, symbol: String,
                              action: @escaping () -> Void) -> ButtonNode {
        let button = ButtonNode(size: size, title: "", fill: .clear, action: action)
        button.removeAllChildren()
        let plate = SKShapeNode(rectOf: size, cornerRadius: min(18, size.height / 2))
        plate.fillColor = Theme.surface.withAlphaComponent(0.85)
        plate.strokeColor = Theme.subtleBorder
        plate.zPosition = -1
        button.addChild(plate)
        let icon = BrandArtwork.symbol(symbol, size: 17, color: Theme.accent)
        icon.position.x = title.isEmpty ? 0 : -size.width / 2 + 24
        button.addChild(icon)
        if !title.isEmpty {
            let text = label(title, size: 13, color: Theme.text, width: size.width - 66, bold: true)
            text.position.x = -size.width / 2 + 43
            button.addChild(text)
        }
        button.isAccessibilityElement = true
        button.accessibilityLabel = title
        button.accessibilityTraits = .button
        return button
    }

    /// Drawn at 3× resolution; animal faces remain the same characters used in all three games.
    private static func illustration(_ game: Game) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100), format: format).image { renderer in
            let context = renderer.cgContext
            func tile(_ rect: CGRect, color: UIColor) {
                color.withAlphaComponent(0.35).setFill()
                UIBezierPath(roundedRect: rect.offsetBy(dx: 0, dy: 3), cornerRadius: 8).fill()
                color.setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: 8).fill()
                UIColor.white.withAlphaComponent(0.65).setStroke()
                let edge = UIBezierPath(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 7)
                edge.lineWidth = 1.5
                edge.stroke()
            }
            func face(_ name: String, _ rect: CGRect) { UIImage(named: name)?.draw(in: rect) }
            switch game {
            case .puzzle:
                context.saveGState()
                context.translateBy(x: 50, y: 50)
                context.rotate(by: -.pi / 20)
                context.translateBy(x: -50, y: -50)
                tile(CGRect(x: 14, y: 18, width: 33, height: 33), color: game.accent)
                tile(CGRect(x: 14, y: 54, width: 33, height: 33), color: game.accent)
                tile(CGRect(x: 50, y: 54, width: 33, height: 33), color: game.accent)
                tile(CGRect(x: 53, y: 12, width: 33, height: 33), color: UIColor(red: 0.99, green: 0.83, blue: 0.47, alpha: 1))
                face("AnimalCat", CGRect(x: 19, y: 34, width: 57, height: 57))
                context.restoreGState()
            case .pop:
                tile(CGRect(x: 9, y: 48, width: 28, height: 32), color: game.accent)
                tile(CGRect(x: 38, y: 39, width: 28, height: 32), color: game.accent)
                tile(CGRect(x: 67, y: 30, width: 28, height: 32), color: game.accent)
                for index in 0..<3 {
                    face("AnimalRabbit", CGRect(x: 9 + index * 29, y: 47 - index * 9, width: 28, height: 28))
                }
                game.ink.withAlphaComponent(0.45).setStroke()
                for (x, y) in [(24.0, 26.0), (78.0, 78.0)] {
                    let spark = UIBezierPath()
                    spark.move(to: CGPoint(x: x - 4, y: y)); spark.addLine(to: CGPoint(x: x + 4, y: y))
                    spark.move(to: CGPoint(x: x, y: y - 4)); spark.addLine(to: CGPoint(x: x, y: y + 4))
                    spark.lineWidth = 2; spark.lineCapStyle = .round; spark.stroke()
                }
            case .spin:
                let ring = UIBezierPath(ovalIn: CGRect(x: 17, y: 17, width: 66, height: 66))
                game.accent.setStroke(); ring.lineWidth = 9; ring.stroke()
                UIColor.white.withAlphaComponent(0.6).setStroke()
                ring.lineWidth = 2; ring.stroke()
                face("AnimalPanda", CGRect(x: 30, y: 29, width: 40, height: 40))
                for (x, y) in [(50.0, 15.0), (21.0, 70.0), (79.0, 70.0)] {
                    tile(CGRect(x: x - 12, y: y - 12, width: 24, height: 24), color: game.accent)
                    face("AnimalFrog", CGRect(x: x - 11, y: y - 11, width: 22, height: 22))
                }
            }
        }
    }
}

private extension UIColor {
    func blended(with other: UIColor, amount: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        var rr: CGFloat = 0, gg: CGFloat = 0, bb: CGFloat = 0, aa: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        other.getRed(&rr, green: &gg, blue: &bb, alpha: &aa)
        return UIColor(red: r + (rr - r) * amount, green: g + (gg - g) * amount,
                       blue: b + (bb - b) * amount, alpha: 1)
    }
}
