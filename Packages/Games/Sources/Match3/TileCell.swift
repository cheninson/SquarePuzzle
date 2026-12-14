//
//  TileCell.swift
//  Match3
//
//  Created by nison chen on 2026/1/6.
//
import UIKit

final class TileCell: UICollectionViewCell {
    static let reuseID = "TileCell"

    private let bg = UIView()
    private let icon = UIImageView()
    private let selectionRing = UIView()
    /// 「尋找」的提示框：粗的深色外框＋白色內框，一起輕輕跳動（不用陰影光暈）
    private let hintRing = UIView()
    private let hintInnerRing = UIView()
    private let baseShadowOpacity: Float = 0.06
    private let baseShadowRadius: CGFloat = 10
    private let baseShadowOffset = CGSize(width: 0, height: 6)

    override init(frame: CGRect) {
        super.init(frame: frame)

        contentView.addSubview(bg)
        bg.layer.cornerRadius = 10
        bg.layer.masksToBounds = true

        contentView.addSubview(selectionRing)
        selectionRing.layer.cornerRadius = 10
        selectionRing.layer.borderWidth = 3
        selectionRing.layer.borderColor = UIColor.yellow.cgColor
        selectionRing.isHidden = true

        contentView.addSubview(icon)
        icon.contentMode = .scaleAspectFit
        icon.tintColor = Palette.text

        contentView.addSubview(hintRing)
        hintRing.layer.borderWidth = 4
        hintRing.layer.borderColor = UIColor(red: 17 / 255, green: 24 / 255, blue: 39 / 255, alpha: 1).cgColor
        hintRing.isUserInteractionEnabled = false
        hintRing.isHidden = true
        hintRing.addSubview(hintInnerRing)
        hintInnerRing.layer.borderWidth = 2.5
        hintInnerRing.layer.borderColor = UIColor.white.cgColor
        hintInnerRing.isUserInteractionEnabled = false

        // subtle shadow（典雅版：不要陰影，邊緣清楚）
        contentView.layer.shadowColor = UIColor.black.cgColor
        contentView.layer.shadowOpacity = baseShadowOpacity
        contentView.layer.shadowRadius = baseShadowRadius
        contentView.layer.shadowOffset = baseShadowOffset
        contentView.layer.masksToBounds = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        bg.frame = contentView.bounds
        selectionRing.frame = contentView.bounds
        hintRing.frame = contentView.bounds
        hintInnerRing.frame = hintRing.bounds.insetBy(dx: 4, dy: 4)
        hintRing.layer.cornerRadius = bg.layer.cornerRadius
        hintInnerRing.layer.cornerRadius = max(bg.layer.cornerRadius - 2, 0)
        let inset: CGFloat = usesArtwork ? 4 : 10
        icon.frame = contentView.bounds.insetBy(dx: inset, dy: inset)
    }

    /// artwork：外層提供的圖片（動物頭貼）；nil 用內建的 SF Symbol
    func configure(kind: TileKind, selected: Bool, isSpecial: Bool = false, artwork: UIImage? = nil) {
        selectionRing.isHidden = !selected

        let (bgColor, iconColor): (UIColor, UIColor) = {
            switch kind {
//            case .heart: return (UIColor.systemRed, UIColor.white)
//            case .diamond: return (UIColor.systemBlue, UIColor.white)
//            case .leaf: return (UIColor.systemGreen, UIColor.white)
//            case .star: return (UIColor.systemOrange, UIColor.white)
//            case .drop: return (UIColor.systemPurple, UIColor.white)
//            case .bolt: return (UIColor.systemBrown, UIColor.white)
            case .heart: return (UIColor.clear, UIColor.systemRed)
            case .diamond: return (UIColor.clear, UIColor.systemCyan)
            case .leaf: return (UIColor.clear, UIColor.systemGreen)
            case .star: return (UIColor.clear, UIColor.systemOrange)
            case .drop: return (UIColor.clear, UIColor.systemBlue)
            case .bolt: return (UIColor.clear, UIColor.systemYellow)
            }
        }()

        // 動物頭貼：每種一個柔和的底色（圓角 3），顏色分得開比較好認；內建圖示維持原樣
        bg.backgroundColor = artwork != nil ? kind.artworkBackground : bgColor
        bg.layer.cornerRadius = artwork != nil ? TileKind.artworkCornerRadius : 10
        selectionRing.layer.cornerRadius = bg.layer.cornerRadius
        // 典雅版：底色換成高對比色（有黃色），選取框改成深色粗框才看得到；也拿掉陰影
        if Palette.elegant {
            selectionRing.layer.borderWidth = 4
            selectionRing.layer.borderColor = UIColor(red: 17 / 255, green: 24 / 255, blue: 39 / 255, alpha: 1).cgColor
            contentView.layer.shadowOpacity = 0
        }
        icon.tintColor = iconColor

        if isSpecial {
            bg.layer.borderWidth = 3
            bg.layer.borderColor = UIColor.white.cgColor
        } else {
            bg.layer.borderWidth = 0
            bg.layer.borderColor = nil
        }
        usesArtwork = artwork != nil
        icon.image = artwork ?? UIImage(systemName: kind.systemImageName)
        setNeedsLayout()
    }

    /// 圖片（頭貼）放大一點，內建圖示維持原本的留白
    private var usesArtwork = false

    func setHinted(_ hinted: Bool) {
        if Palette.elegant {
            // 典雅版：不用陰影光暈；顯示粗框（深色＋白色）並輕輕跳動，一眼看得到
            hintRing.isHidden = !hinted
            layer.removeAnimation(forKey: "hintPulse")
            contentView.layer.shadowOpacity = 0
            transform = .identity
            if hinted {
                let pulse = CABasicAnimation(keyPath: "transform.scale")
                pulse.fromValue = 1.0
                pulse.toValue = 1.08
                pulse.duration = 0.45
                pulse.autoreverses = true
                pulse.repeatCount = .infinity
                pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                layer.add(pulse, forKey: "hintPulse")
            }
            return
        }
        if hinted {
            contentView.layer.shadowOpacity = 0.8
            contentView.layer.shadowRadius = 5
            contentView.layer.shadowOffset = CGSize(width: 0, height: 2)
            transform = CGAffineTransform(scaleX: 1.05, y: 1.05)
        } else {
            contentView.layer.shadowOpacity = baseShadowOpacity
            contentView.layer.shadowRadius = baseShadowRadius
            contentView.layer.shadowOffset = baseShadowOffset
            transform = .identity
        }
    }
    override func prepareForReuse() {
        super.prepareForReuse()
        contentView.transform = .identity
        contentView.alpha = 1
        contentView.isHidden = false
        bg.layer.borderWidth = 0
        bg.layer.borderColor = nil
        icon.image = nil
        setHinted(false)
        transform = .identity
    }
}

// MARK: - 動物頭貼的底色

extension TileKind {
    static let artworkCornerRadius: CGFloat = 3

    /// 每種圖示的底色。典雅版：高對比的紅、藍、綠、黃、紫、青（深色模式也一樣，棋盤維持淺色）；
    /// 原本：粉嫩色（櫻花粉、天空藍、薄荷綠、蜜桃橘、薰衣草紫、奶油黃）
    var artworkBackground: UIColor {
        guard Palette.elegant else {
            switch self {
            case .heart:   return UIColor(red: 0.98, green: 0.78, blue: 0.82, alpha: 1)
            case .diamond: return UIColor(red: 0.73, green: 0.87, blue: 0.97, alpha: 1)
            case .leaf:    return UIColor(red: 0.76, green: 0.91, blue: 0.77, alpha: 1)
            case .star:    return UIColor(red: 0.99, green: 0.84, blue: 0.68, alpha: 1)
            case .drop:    return UIColor(red: 0.84, green: 0.79, blue: 0.96, alpha: 1)
            case .bolt:    return UIColor(red: 0.98, green: 0.92, blue: 0.62, alpha: 1)
            }
        }
        // 深色那組先保留（第二個參數），目前一律用淺色
        func pair(_ l: (CGFloat, CGFloat, CGFloat), _ d: (CGFloat, CGFloat, CGFloat)) -> UIColor {
            UIColor(red: l.0 / 255, green: l.1 / 255, blue: l.2 / 255, alpha: 1)
        }
        // 高對比：跟動物轉轉同一組鮮明色，色相分得很開（不用橘色，很多動物本身是橘色）
        switch self {
        case .heart:   return pair((227, 51, 51), (227, 51, 51))      // 紅
        case .diamond: return pair((28, 97, 217), (28, 97, 217))      // 藍
        case .leaf:    return pair((38, 158, 64), (38, 158, 64))      // 綠
        case .star:    return pair((255, 199, 0), (255, 199, 0))      // 黃
        case .drop:    return pair((128, 61, 209), (128, 61, 209))    // 紫
        case .bolt:    return pair((0, 184, 204), (0, 184, 204))      // 青
        }
    }

    /// 計分卡、關卡開場、結果頁用的小圖：底色圓角方塊 + 頭貼（跟盤面上一樣）
    /// traits：用哪個外觀（淺色／深色）畫底色
    func artworkBadge(_ artwork: UIImage, size: CGFloat, traits: UITraitCollection = .current) -> UIImage {
        let rect = CGRect(x: 0, y: 0, width: size, height: size)
        let background = artworkBackground.resolvedColor(with: traits)
        return UIGraphicsImageRenderer(size: rect.size).image { _ in
            background.setFill()
            UIBezierPath(roundedRect: rect, cornerRadius: Self.artworkCornerRadius).fill()
            let inset = size * 0.08
            artwork.draw(in: rect.insetBy(dx: inset, dy: inset))
        }
    }
}

