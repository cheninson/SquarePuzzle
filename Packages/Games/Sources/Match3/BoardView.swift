//
//  BoardView.swift
//  Match3
//
//  Created by nison chen on 2026/1/6.
//

import UIKit

protocol BoardViewDelegate: AnyObject {
    func boardViewDidTapCell(_ pos: Pos)
}
let debugTouchPicking = false
let debugInputFlow = false

final class BoardView: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    weak var delegate: BoardViewDelegate?

    private let engine: GameEngine
    private let collectionView: UICollectionView
    var specialDisplayKind: TileKind = .heart
    private var temporarilyHidden: Set<Pos> = []
    private var hintPositions: Set<Pos> = []

    var selected: Pos? = nil {
        didSet { collectionView.reloadData() }
    }
    private let spacing: CGFloat = 4
    // MARK: - Touch Debug
    init(engine: GameEngine) {
        self.engine = engine

        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 4
        layout.minimumInteritemSpacing = 4

        self.collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        clipsToBounds = true
        collectionView.clipsToBounds = true

        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(TileCell.self, forCellWithReuseIdentifier: TileCell.reuseID)

        addSubview(collectionView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        collectionView.frame = bounds
    }

    func reload() {
        collectionView.reloadData()
    }

    func updateHintPositions(_ positions: Set<Pos>) {
        let affected = hintPositions.union(positions)
        hintPositions = positions
        affected.forEach { updateCell(at: $0) }
    }

    func setTemporarilyHidden(_ positions: [Pos], hidden: Bool) {
        if hidden {
            temporarilyHidden.formUnion(positions)
        } else {
            positions.forEach { temporarilyHidden.remove($0) }
        }
        positions.forEach { pos in
            if let cell = cell(at: pos) {
                cell.isHidden = hidden
            }
        }
    }

    func cellSize() -> CGFloat {
        layoutIfNeeded()
        let spacing: CGFloat = 4
        let totalSpacing = spacing * CGFloat(engine.cols - 1)
        return floor((bounds.width - totalSpacing) / CGFloat(engine.cols))
    }


    func reloadAndLayout() {
        collectionView.reloadData()
        collectionView.layoutIfNeeded()
    }

    // MARK: UICollectionView

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        engine.rows * engine.cols
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: TileCell.reuseID, for: indexPath) as! TileCell
        cell.isHidden = false
        cell.contentView.isHidden = false
        cell.contentView.transform = .identity
        cell.transform = .identity
        let r = indexPath.item / engine.cols
        let c = indexPath.item % engine.cols
        let pos = Pos(r: r, c: c)

        let tile = engine.tile(at: pos)
        if let tile {
            let displayKind = tile.isSpecial ? specialDisplayKind : tile.kind
            cell.configure(kind: displayKind, selected: pos == selected, isSpecial: tile.isSpecial,
                           artwork: engine.artwork(for: displayKind))
            cell.contentView.alpha = 1
        } else {
            cell.configure(kind: specialDisplayKind, selected: false, isSpecial: false,
                           artwork: engine.artwork(for: specialDisplayKind))
            cell.contentView.alpha = 0
        }
        if temporarilyHidden.contains(pos) {
            cell.isHidden = true
        }
        cell.setHinted(hintPositions.contains(pos))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let r = indexPath.item / engine.cols
        let c = indexPath.item % engine.cols
        delegate?.boardViewDidTapCell(Pos(r: r, c: c))
    }

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        // 6x6 with tighter spacing
        let spacing: CGFloat = 4
        let totalSpacing = spacing * CGFloat(engine.cols - 1)
        let w = (bounds.width - totalSpacing) / CGFloat(engine.cols)
        return CGSize(width: floor(w), height: floor(w))
    }
    func cell(at pos: Pos) -> UICollectionViewCell? {
        let idx = pos.r * engine.cols + pos.c
        return collectionView.cellForItem(at: IndexPath(item: idx, section: 0))
    }

    func frameInBoard(for pos: Pos) -> CGRect? {
        collectionView.layoutIfNeeded()   // ✅ 補上這行
        let idx = pos.r * engine.cols + pos.c
        guard let attr = collectionView.layoutAttributesForItem(at: IndexPath(item: idx, section: 0)) else { return nil }
        return collectionView.convert(attr.frame, to: self)
    }


    func reloadCell(at pos: Pos) {
        let idx = pos.r * engine.cols + pos.c
        let indexPath = IndexPath(item: idx, section: 0)
        collectionView.reloadItems(at: [indexPath])
    }

    func updateCell(at pos: Pos) {
        guard let cell = cell(at: pos) as? TileCell else { return }
        let tile = engine.tile(at: pos)
        if let tile {
            let displayKind = tile.isSpecial ? specialDisplayKind : tile.kind
            cell.configure(kind: displayKind, selected: pos == selected, isSpecial: tile.isSpecial,
                           artwork: engine.artwork(for: displayKind))
            cell.contentView.alpha = 1
        } else {
            cell.configure(kind: specialDisplayKind, selected: false, isSpecial: false,
                           artwork: engine.artwork(for: specialDisplayKind))
            cell.contentView.alpha = 0
        }
        cell.isHidden = temporarilyHidden.contains(pos)
        cell.setHinted(hintPositions.contains(pos))
    }


    private func nearestPositionByLayout(to locationInBoard: CGPoint) -> Pos? {
        collectionView.layoutIfNeeded()

        // 轉成 collectionView 座標
        let p = collectionView.convert(locationInBoard, from: self)

        let total = engine.rows * engine.cols
        var bestIndex: Int?
        var bestDist2 = CGFloat.greatestFiniteMagnitude

        for i in 0..<total {
            let ip = IndexPath(item: i, section: 0)
            guard let attr = collectionView.layoutAttributesForItem(at: ip) else { continue }
            let c = attr.center
            let dx = p.x - c.x
            let dy = p.y - c.y
            let d2 = dx*dx + dy*dy
            if d2 < bestDist2 {
                bestDist2 = d2
                bestIndex = i
            }
        }

        guard let idx = bestIndex else { return nil }
        return Pos(r: idx / engine.cols, c: idx % engine.cols)
    }



    private func positionContainingPoint(_ locationInBoard: CGPoint) -> Pos? {
        collectionView.layoutIfNeeded()
        let p = collectionView.convert(locationInBoard, from: self)

        let total = engine.rows * engine.cols
        for i in 0..<total {
            let ip = IndexPath(item: i, section: 0)
            guard let attr = collectionView.layoutAttributesForItem(at: ip) else { continue }
            if attr.frame.insetBy(dx: -1, dy: -1).contains(p) {
                return Pos(r: i / engine.cols, c: i % engine.cols)
            }
        }
        return nil
    }
    private func positionWithGapOwnership(at locationInBoard: CGPoint) -> Pos? {
        layoutIfNeeded()
        collectionView.layoutIfNeeded()

        // 轉成 collectionView 座標
        let p = collectionView.convert(locationInBoard, from: self)

        let cell = cellSizeFromLayout()
        let step = cell + spacing
        if step <= 0 { return nil }

        func indexFor(_ value: CGFloat, max: Int) -> Int? {
            // value 是 x 或 y
            if max <= 0 { return nil }

            // 先估算落在哪個「step 區塊」
            var base = Int(floor(value / step))
            if base < 0 { base = 0 }
            if base >= max { base = max - 1 }

            // 這個 step 內的 offset
            let offset = value - CGFloat(base) * step

            if offset < 0 {
                return 0
            } else if offset <= cell {
                // 在 cell 內 → 就是 base
                return base
            } else {
                // 在 gap 內：用「前半段歸左/上，後半段歸右/下」
                let gapOffset = offset - cell // 0...spacing
                if gapOffset <= spacing * 0.5 {
                    return base
                } else {
                    return min(base + 1, max - 1)
                }
            }
        }

        guard
            let col = indexFor(p.x, max: engine.cols),
            let row = indexFor(p.y, max: engine.rows)
        else { return nil }

        return Pos(r: row, c: col)
    }
    private func debugPositionWithGapOwnership(at locationInBoard: CGPoint) -> Pos? {
        layoutIfNeeded()
        collectionView.layoutIfNeeded()

        let p = collectionView.convert(locationInBoard, from: self)

        let cell = cellSizeFromLayout()
        let step = cell + spacing
        dbg("gapOwnership: location(inCV)=\(p), cell=\(cell), spacing=\(spacing), step=\(step)")
        guard step > 0 else { dbg("gapOwnership: step<=0 → nil"); return nil }

        func indexFor(_ value: CGFloat, max: Int, axis: String) -> Int? {
            guard max > 0 else { return nil }

            var base = Int(floor(value / step))
            if base < 0 { base = 0 }
            if base >= max { base = max - 1 }

            let offset = value - CGFloat(base) * step
            dbg("gapOwnership[\(axis)]: value=\(value) base=\(base) offsetInStep=\(offset)")

            if offset < 0 {
                dbg("gapOwnership[\(axis)]: offset<0 → 0")
                return 0
            } else if offset <= cell {
                dbg("gapOwnership[\(axis)]: inside cell → \(base)")
                return base
            } else {
                let gapOffset = offset - cell
                let goRightOrDown = gapOffset > spacing * 0.5
                let chosen = goRightOrDown ? min(base + 1, max - 1) : base
                dbg("gapOwnership[\(axis)]: inside GAP gapOffset=\(gapOffset) half=\(spacing*0.5) → choose \(chosen) (\(goRightOrDown ? "right/down" : "left/up"))")
                return chosen
            }
        }

        guard
            let c = indexFor(p.x, max: engine.cols, axis: "x"),
            let r = indexFor(p.y, max: engine.rows, axis: "y")
        else {
            dbg("gapOwnership: cannot resolve r/c → nil")
            return nil
        }

        let pos = Pos(r: r, c: c)
        dbg("gapOwnership: result pos=\(pos)")
        return pos
    }

    // ✅ 起始用這個（含縫隙歸屬）
    func position(at location: CGPoint) -> Pos? {
        positionWithGapOwnership(at: location)
    }

    // 你原本的 nearestPosition 可以留著當 fallback（可選）
    func nearestPosition(to location: CGPoint) -> Pos? {
        positionWithGapOwnership(at: location) ?? nearestPositionByLayout(to: location)
    }

    private func cellSizeFromLayout() -> CGFloat {
        collectionView.layoutIfNeeded()
        // 取任一格的 attributes 來拿「真實」寬度，避免 floor/round 誤差
        if let attr = collectionView.layoutAttributesForItem(at: IndexPath(item: 0, section: 0)) {
            return attr.size.width
        }
        return cellSize() // fallback
    }
    private func indexPathAtPoint(_ locationInBoard: CGPoint) -> IndexPath? {
        collectionView.layoutIfNeeded()

        // 先把點 clamp 進 bounds，避免非常靠邊時出現 -0.x / width+0.x
        let clamped = CGPoint(
            x: min(max(locationInBoard.x, 0), bounds.width - 0.01),
            y: min(max(locationInBoard.y, 0), bounds.height - 0.01)
        )

        // 轉成 collectionView 座標
        let p = collectionView.convert(clamped, from: self)

        // 邊界誤差專用：往左/上推一點點，避免落在右/下那格
        let eps: CGFloat = 0.9
        let candidates: [CGPoint] = [
            p,
            CGPoint(x: p.x - eps, y: p.y),
            CGPoint(x: p.x, y: p.y - eps),
            CGPoint(x: p.x - eps, y: p.y - eps),
        ]

        for pt in candidates {
            if let ip = collectionView.indexPathForItem(at: pt) {
                return ip
            }
        }
        return nil
    }

//    func startPosition(at location: CGPoint) -> Pos? {
//        // ✅ 最優先：用 UIKit 命中哪個 item（最穩）
//        if let ip = indexPathAtPoint(location) {
//            return Pos(r: ip.item / engine.cols, c: ip.item % engine.cols)
//        }
//
//        // ✅ 如果真的落在縫隙或 layout 取不到，再用你的 gap ownership
//        return positionWithGapOwnership(at: location)
//    }
    func startPosition(at location: CGPoint) -> Pos? {
        dbg("startPosition BEGIN location(inBoard)=\(location) bounds=\(bounds.size)")

        // ① 最優先：UIKit 命中 item（最穩，通常能直接解決你說的右/下誤判）
        if let (ip, reason) = indexPathAtPointWithNudges(location) {
            let pos = Pos(r: ip.item / engine.cols, c: ip.item % engine.cols)
            dbg("✅ choose \(pos) because \(reason)")
            return pos
        } else {
            dbg("① indexPathForItem miss → next method")
        }

        // ② 次要：你原本的 frame.contains 掃描
        if let p = positionContainingPoint(location) {
            dbg("✅ choose \(p) because positionContainingPoint(frame.contains) hit")
            return p
        } else {
            dbg("② positionContainingPoint miss → next method")
        }

        // ③ 再來：gap ownership（真正落在縫隙才應該走到這）
        if let p = debugPositionWithGapOwnership(at: location) {
            dbg("✅ choose \(p) because gapOwnership decided")
            return p
        } else {
            dbg("③ gapOwnership failed → no startPosition")
            return nil
        }
    }

    private func indexPathAtPointWithNudges(_ locationInBoard: CGPoint) -> (IndexPath, String)? {
        collectionView.layoutIfNeeded()

        // Clamp 進 BoardView bounds，避免 -0.x 或 width+0.x 之類的點
        let clamped = CGPoint(
            x: min(max(locationInBoard.x, 0), bounds.width - 0.01),
            y: min(max(locationInBoard.y, 0), bounds.height - 0.01)
        )

        let p = collectionView.convert(clamped, from: self)

        // 專門處理「靠右/靠下邊界」：往左/往上 nudges
        let eps: CGFloat = 0.9
        let candidates: [(CGPoint, String)] = [
            (p, "raw"),
            (CGPoint(x: p.x - eps, y: p.y), "nudgeLeft"),
            (CGPoint(x: p.x, y: p.y - eps), "nudgeUp"),
            (CGPoint(x: p.x - eps, y: p.y - eps), "nudgeLeftUp")
        ]

        for (pt, tag) in candidates {
            if let ip = collectionView.indexPathForItem(at: pt) {
                return (ip, "indexPathForItem(at:) hit (\(tag)) pt=\(pt)")
            }
        }
        return nil
    }

    

    private func dbg(_ msg: String) {
        guard debugTouchPicking else { return }
        print("🧩[BoardView] \(msg)")
    }



}
