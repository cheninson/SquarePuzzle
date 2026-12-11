import Foundation
import CoreGraphics

/// Run with PieceOutline.swift as a standalone macOS executable.
@main
struct PieceOutlineTests {
    typealias Tile = (column: Int, row: Int)

    static func counts(_ path: CGPath) -> (loops: Int, curves: Int) {
        var loops = 0, curves = 0
        path.applyWithBlock { pointer in
            if pointer.pointee.type == .moveToPoint { loops += 1 }
            if pointer.pointee.type == .addCurveToPoint { curves += 1 }
        }
        return (loops, curves)
    }

    static func verify(_ cells: [Tile], label: String) {
        let size: CGFloat = 40
        let origin = CGPoint(x: 13, y: 29)
        let path = PieceOutline.path(cells: cells, cellSize: size, origin: origin,
                                     inset: size * 0.035, cornerRadius: size * 0.16)
        let minX = cells.map(\.column).min()!, maxX = cells.map(\.column).max()!
        let minY = cells.map(\.row).min()!, maxY = cells.map(\.row).max()!
        for row in (minY - 1)...(maxY + 1) {
            for column in (minX - 1)...(maxX + 1) {
                let occupied = cells.contains { $0.column == column && $0.row == row }
                let center = CGPoint(x: origin.x + (CGFloat(column) + 0.5) * size,
                                     y: origin.y - (CGFloat(row) + 0.5) * size)
                precondition(path.contains(center, using: .winding) == occupied,
                             "\(label): wrong occupancy at (\(column),\(row))")
            }
        }
        for cell in cells {
            if cells.contains(where: { $0.column == cell.column + 1 && $0.row == cell.row }) {
                let seam = CGPoint(x: origin.x + CGFloat(cell.column + 1) * size,
                                   y: origin.y - (CGFloat(cell.row) + 0.5) * size)
                precondition(path.contains(seam, using: .winding), "\(label): horizontal cells disconnected")
            }
            if cells.contains(where: { $0.column == cell.column && $0.row == cell.row + 1 }) {
                let seam = CGPoint(x: origin.x + (CGFloat(cell.column) + 0.5) * size,
                                   y: origin.y - CGFloat(cell.row + 1) * size)
                precondition(path.contains(seam, using: .winding), "\(label): vertical cells disconnected")
            }
        }
        let bounds = path.boundingBoxOfPath
        precondition(bounds.minX >= origin.x + CGFloat(minX) * size - 0.001)
        precondition(bounds.maxX <= origin.x + CGFloat(maxX + 1) * size + 0.001)
        precondition(bounds.maxY <= origin.y - CGFloat(minY) * size + 0.001)
        precondition(bounds.minY >= origin.y - CGFloat(maxY + 1) * size - 0.001)
    }

    static func main() {
        let rectangle: [Tile] = [(0,0),(1,0),(0,1),(1,1)]
        let rectPath = PieceOutline.path(cells: rectangle, cellSize: 40, inset: 1.4, cornerRadius: 6.4)
        let rectCounts = counts(rectPath)
        precondition(rectCounts.loops == 1 && rectCounts.curves == 4,
                     "A 2×2 piece must have one outer contour with four rounded corners, not four tiles")
        let lShape: [Tile] = [(0,0),(0,1),(1,1)]
        let lCounts = counts(PieceOutline.path(cells: lShape, cellSize: 40, inset: 1.4, cornerRadius: 6.4))
        precondition(lCounts.loops == 1 && lCounts.curves == 6)
        let ring: [Tile] = (0..<9).filter { $0 != 4 }.map { ($0 % 3, $0 / 3) }
        let ringCounts = counts(PieceOutline.path(cells: ring, cellSize: 40, inset: 1.4, cornerRadius: 6.4))
        precondition(ringCounts.loops == 2 && ringCounts.curves == 8, "A hole must remain a separate empty contour")
        verify(rectangle, label: "rectangle")
        verify(lShape, label: "L shape")
        verify(ring, label: "ring")

        // Exhaust all 3×3 occupancies, including holes, disconnected components and diagonal contacts.
        for mask in 1..<512 {
            let cells: [Tile] = (0..<9).filter { mask & (1 << $0) != 0 }.map { ($0 % 3, $0 / 3) }
            verify(cells, label: "3×3 mask \(mask)")
        }

        var seed: UInt64 = 0x534E415053515541
        func random(_ limit: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 32) % UInt64(limit))
        }
        for sample in 0..<100 {
            var cells: [Tile] = [(0,0)]
            for _ in 0..<(15 + random(60)) {
                let cell = cells[random(cells.count)]
                let direction = [(1,0),(0,1),(-1,0),(0,-1)][random(4)]
                let next = (column: cell.column + direction.0, row: cell.row + direction.1)
                if !cells.contains(where: { $0.column == next.column && $0.row == next.row }) { cells.append(next) }
            }
            for rotation in 0..<4 {
                verify(cells, label: "sample \(sample), rotation \(rotation)")
                cells = cells.map { (-$0.row - 1, $0.column) }
            }
        }
        precondition(PieceOutline.path(cells: [], cellSize: 40).isEmpty)
        precondition(PieceOutline.path(cells: rectangle, cellSize: 0).isEmpty)
        print("PASS: seamless rectangle, L corners, preserved holes, 511 small-grid shapes, 100 larger shapes in all four rotations")
    }
}
