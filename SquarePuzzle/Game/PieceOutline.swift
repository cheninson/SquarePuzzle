import CoreGraphics

/// Traces only exposed cell edges, including hole boundaries, into one rounded piece silhouette.
enum PieceOutline {
    private struct Vertex: Hashable {
        let x: Int
        let y: Int
    }

    private struct Edge: Hashable {
        let start: Vertex
        let end: Vertex

        // Clockwise directions in the game's row-down grid.
        var direction: Int {
            if end.x > start.x { return 0 }
            if end.y > start.y { return 1 }
            if end.x < start.x { return 2 }
            return 3
        }
    }

    /// `origin` is the top-left grid corner; SpriteKit's y axis points up.
    static func path(cells: [(column: Int, row: Int)], cellSize: CGFloat,
                     origin: CGPoint = .zero, inset: CGFloat = 0,
                     cornerRadius: CGFloat = 0) -> CGPath {
        let path = CGMutablePath()
        guard cellSize > 0, !cells.isEmpty else { return path }
        let occupied = Set(cells.map { Vertex(x: $0.column, y: $0.row) })
        var remaining = Set<Edge>()
        for cell in occupied {
            let x = cell.x, y = cell.y
            if !occupied.contains(Vertex(x: x, y: y - 1)) {
                remaining.insert(Edge(start: Vertex(x: x, y: y), end: Vertex(x: x + 1, y: y)))
            }
            if !occupied.contains(Vertex(x: x + 1, y: y)) {
                remaining.insert(Edge(start: Vertex(x: x + 1, y: y), end: Vertex(x: x + 1, y: y + 1)))
            }
            if !occupied.contains(Vertex(x: x, y: y + 1)) {
                remaining.insert(Edge(start: Vertex(x: x + 1, y: y + 1), end: Vertex(x: x, y: y + 1)))
            }
            if !occupied.contains(Vertex(x: x - 1, y: y)) {
                remaining.insert(Edge(start: Vertex(x: x, y: y + 1), end: Vertex(x: x, y: y)))
            }
        }
        let outgoing = Dictionary(grouping: remaining, by: \.start)
        let padding = min(max(0, inset), cellSize * 0.2)
        let radius = max(0, cornerRadius)

        while let first = remaining.min(by: {
            if $0.start.y != $1.start.y { return $0.start.y < $1.start.y }
            if $0.start.x != $1.start.x { return $0.start.x < $1.start.x }
            return $0.direction < $1.direction
        }) {
            var loop = [first.start]
            var edge = first
            while true {
                remaining.remove(edge)
                let vertex = edge.end
                if vertex == first.start { break }
                loop.append(vertex)
                // At diagonal contacts, turn around the filled side instead of crossing contours.
                let priorities = [1, 0, 3, 2]
                guard let next = outgoing[vertex]?.filter({ remaining.contains($0) }).min(by: {
                    let lhs = ($0.direction - edge.direction + 4) % 4
                    let rhs = ($1.direction - edge.direction + 4) % 4
                    return priorities.firstIndex(of: lhs)! < priorities.firstIndex(of: rhs)!
                }) else { break }
                edge = next
            }

            // Straight grid vertices are not corners and must not acquire seams or scallops.
            let corners = loop.indices.filter { index in
                let previous = loop[(index + loop.count - 1) % loop.count]
                let current = loop[index]
                let next = loop[(index + 1) % loop.count]
                let ax = current.x - previous.x, ay = current.y - previous.y
                let bx = next.x - current.x, by = next.y - current.y
                return ax * by - ay * bx != 0 || ax * bx + ay * by <= 0
            }.map { loop[$0] }
            guard corners.count >= 3 else { continue }
            let points = corners.map {
                CGPoint(x: origin.x + CGFloat($0.x) * cellSize,
                        y: origin.y - CGFloat($0.y) * cellSize)
            }
            let insetPoints = points.indices.map { index in
                let previous = points[(index + points.count - 1) % points.count]
                let current = points[index]
                let next = points[(index + 1) % points.count]
                let incoming = unit(from: previous, to: current)
                let outgoing = unit(from: current, to: next)
                // Every directed edge has the solid region on its right, even around holes.
                return CGPoint(x: current.x + padding * (incoming.dy + outgoing.dy),
                               y: current.y - padding * (incoming.dx + outgoing.dx))
            }
            for index in insetPoints.indices {
                let previous = insetPoints[(index + insetPoints.count - 1) % insetPoints.count]
                let current = insetPoints[index]
                let next = insetPoints[(index + 1) % insetPoints.count]
                let incoming = unit(from: previous, to: current)
                let outgoing = unit(from: current, to: next)
                let r = min(radius, distance(previous, current) * 0.49, distance(current, next) * 0.49)
                let entry = CGPoint(x: current.x - incoming.dx * r, y: current.y - incoming.dy * r)
                let exit = CGPoint(x: current.x + outgoing.dx * r, y: current.y + outgoing.dy * r)
                if index == 0 { path.move(to: entry) } else { path.addLine(to: entry) }
                if r > 0 {
                    let tangent = r * 0.5522847498307936
                    path.addCurve(to: exit,
                                  control1: CGPoint(x: entry.x + incoming.dx * tangent, y: entry.y + incoming.dy * tangent),
                                  control2: CGPoint(x: exit.x - outgoing.dx * tangent, y: exit.y - outgoing.dy * tangent))
                }
            }
            path.closeSubpath()
        }
        return path
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(b.x - a.x, b.y - a.y)
    }

    private static func unit(from a: CGPoint, to b: CGPoint) -> CGVector {
        let length = distance(a, b)
        guard length > 0 else { return .zero }
        return CGVector(dx: (b.x - a.x) / length, dy: (b.y - a.y) / length)
    }
}
