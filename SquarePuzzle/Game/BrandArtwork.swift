import SpriteKit
import UIKit

/// Shared palette and original, resolution-independent artwork for the home screen.
enum BrandArtwork {
    // 顏色跟著外觀（淺色／深色）走，定義在 Theme
    static var background: UIColor { Theme.background }
    static var mint: UIColor { Theme.accent }
    static var muted: UIColor { Theme.muted }
    static var surface: UIColor { Theme.surface }

    static let heroTexture: SKTexture = {
        let texture = SKTexture(imageNamed: "AnimalHomeHero")
        texture.filteringMode = .linear
        texture.usesMipmaps = true
        return texture
    }()

    static func backdrop(size: CGSize) -> SKSpriteNode {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // A small gradient texture stretches cleanly on phones and iPads.
        let image = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 512), format: format).image { renderer in
            let context = renderer.cgContext
            background.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 256, height: 512))
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: [Theme.glow.cgColor,
                                               background.withAlphaComponent(0).cgColor] as CFArray,
                                      locations: [0, 1])!
            context.drawRadialGradient(gradient, startCenter: CGPoint(x: 128, y: 170), startRadius: 0,
                                       endCenter: CGPoint(x: 128, y: 170), endRadius: 240, options: [])
        }
        let node = SKSpriteNode(texture: SKTexture(image: image), size: size)
        node.position = CGPoint(x: size.width / 2, y: size.height / 2)
        node.zPosition = -10
        return node
    }

    static func symbol(_ name: String, size: CGFloat, color: UIColor) -> SKSpriteNode {
        let configuration = UIImage.SymbolConfiguration(pointSize: size, weight: .semibold)
        guard let image = UIImage(systemName: name, withConfiguration: configuration) else { return SKSpriteNode() }
        // Bake symbol tint into pixels: SpriteKit textures do not retain UIImage rendering modes.
        let raster = UIGraphicsImageRenderer(size: image.size).image { _ in
            image.withTintColor(color, renderingMode: .alwaysOriginal)
                .draw(in: CGRect(origin: .zero, size: image.size))
        }
        return SKSpriteNode(texture: SKTexture(image: raster))
    }
}
