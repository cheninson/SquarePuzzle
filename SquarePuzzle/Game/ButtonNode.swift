import SpriteKit
import UIKit

/// 簡單的圓角按鈕：放開手指時若仍在按鈕上才觸發。
final class ButtonNode: SKNode {
    let buttonSize: CGSize
    let isEnabled: Bool
    let action: () -> Void

    init(size: CGSize,
         title: String,
         subtitle: String? = nil,
         fill: SKColor,
         titleSize: CGFloat = 18,
         enabled: Bool = true,
         titleColor: SKColor? = nil,
         borderColor: SKColor? = nil,
         action: @escaping () -> Void) {
        buttonSize = size
        isEnabled = enabled
        self.action = action
        super.init()

        let bg = SKShapeNode(rectOf: size, cornerRadius: min(14, size.height * 0.3))
        bg.fillColor = fill
        bg.strokeColor = borderColor ?? (enabled ? Theme.border : Theme.subtleBorder)
        // 沒指定文字顏色時，依底色亮度自動選（亮底深字、暗底白字）
        let titleColor = titleColor ?? Theme.readableText(on: fill)
        bg.lineWidth = 1
        addChild(bg)

        let titleLabel = SKLabelNode(fontNamed: AppFont.semibold)
        titleLabel.text = title
        titleLabel.fontSize = titleSize
        titleLabel.fontColor = titleColor.withAlphaComponent(enabled ? 1 : 0.4)
        titleLabel.verticalAlignmentMode = .center
        titleLabel.position = CGPoint(x: 0, y: subtitle == nil ? 0 : size.height * 0.14)
        addChild(titleLabel)

        if let subtitle {
            let sub = SKLabelNode(fontNamed: AppFont.regular)
            sub.text = subtitle
            sub.fontSize = max(10, titleSize * 0.6)
            sub.fontColor = titleColor.withAlphaComponent(enabled ? 0.7 : 0.35)
            sub.verticalAlignmentMode = .center
            sub.position = CGPoint(x: 0, y: -size.height * 0.22)
            addChild(sub)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// p 為 scene 座標
    func hit(_ p: CGPoint, in scene: SKNode) -> Bool {
        let local = convert(p, from: scene)
        return abs(local.x) <= buttonSize.width / 2 + 4 && abs(local.y) <= buttonSize.height / 2 + 4
    }

    func setPressed(_ pressed: Bool) {
        removeAction(forKey: "press")
        run(.scale(to: pressed ? 0.94 : 1, duration: 0.06), withKey: "press")
    }
}
