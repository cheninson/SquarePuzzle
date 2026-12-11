import SpriteKit

/// Shared transparent sprites. A piece keeps its animal through moves, saves and rotations.
enum AnimalFaceArtwork {
    static let assetNames = AnimalRoster.assetNames

    private static let textures: [SKTexture] = assetNames.map {
        let texture = SKTexture(imageNamed: $0)
        texture.filteringMode = .linear
        texture.usesMipmaps = true
        return texture
    }

    static func node(animalID: String, cellSize: CGFloat, locked: Bool) -> SKSpriteNode {
        let index = assetNames.firstIndex(of: animalID) ?? 0
        let side = cellSize * 0.92
        let node = SKSpriteNode(texture: textures[index], size: CGSize(width: side, height: side))
        node.name = "animalFace"
        node.zPosition = 1
        node.alpha = locked ? 0.8 : 1
        return node
    }
}
