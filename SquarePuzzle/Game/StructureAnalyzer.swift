import Foundation

/// 題目結構難度分析（不需要玩家資料）。
///
/// 做法：沿著正解模擬玩家放板塊。每一步找「最受限的空格」（能放進去的板塊最少的那一格），
/// 數那一格有幾種放得下的放法（包含錯的、所有旋轉方向），取 log2 加總，得到「判斷量」D。
/// 選擇越多、越需要思考，題目越難。
///
/// 再和同樣大小的「典型判斷量」比較（用 1,620 道模擬題目擬合）：
///   D_typ = e^0.1134 × 板塊數^1.9095 × 邊長^-0.7451
///   結構預估單位 = 2.0 × (D / D_typ)^2.5      （1 單位 = 邊長 × 板塊數 秒）
/// 模擬題目的分布約為 ★1 6%、★2 15%、★3 50%、★4 26%、★5 2%。
///
/// 純計算、只用 Int，可以在背景執行緒跑（nonisolated）。
nonisolated enum StructureAnalyzer {
    /// 典型題目的預估單位（落在 ★3）
    static let typicalUnits = 2.0
    static let exponent = 2.5

    /// pieces：每塊在正解裡佔的格子（盤面 index = r × n + c）
    static func decisionLoad(gridSize n: Int, pieces: [[Int]]) -> Double {
        let total = n * n
        guard n > 0, !pieces.isEmpty else { return 0 }

        // 每塊所有放法（4 個方向 × 所有位置），用格子 index 陣列表示
        var placements: [[[Int]]] = []
        for cells in pieces {
            let shape = cells.map { ($0 % n, $0 / n) }
            var seen = Set<[Int]>()
            var list: [[Int]] = []
            var current = normalized(shape)
            for _ in 0..<4 {
                let w = (current.map(\.0).max() ?? 0) + 1
                let h = (current.map(\.1).max() ?? 0) + 1
                if w <= n && h <= n {
                    for oy in 0...(n - h) {
                        for ox in 0...(n - w) {
                            let placed = current.map { (oy + $0.1) * n + (ox + $0.0) }.sorted()
                            if seen.insert(placed).inserted { list.append(placed) }
                        }
                    }
                }
                current = normalized(current.map { (-$0.1, $0.0) })   // 順時針轉 90°
            }
            placements.append(list)
        }

        // 每一格會被哪些放法蓋到
        var cover = Array(repeating: [(piece: Int, placement: Int)](), count: total)
        for (p, list) in placements.enumerated() {
            for (k, cells) in list.enumerated() {
                for cell in cells { cover[cell].append((p, k)) }
            }
        }

        // 正解：每一格屬於哪一塊
        var owner = Array(repeating: -1, count: total)
        for (p, cells) in pieces.enumerated() {
            for cell in cells where cell >= 0 && cell < total { owner[cell] = p }
        }

        var filled = Array(repeating: false, count: total)
        var used = Array(repeating: false, count: pieces.count)
        var load = 0.0

        for _ in 0..<pieces.count {
            var bestCell = -1
            var bestCount = Int.max
            for cell in 0..<total where !filled[cell] {
                var count = 0
                for entry in cover[cell] where !used[entry.piece] {
                    if placements[entry.piece][entry.placement].allSatisfy({ !filled[$0] }) {
                        count += 1
                        if count >= bestCount { break }
                    }
                }
                if count < bestCount {
                    bestCount = count
                    bestCell = cell
                    if count <= 1 { break }
                }
            }
            guard bestCell >= 0 else { break }
            load += log2(Double(max(1, bestCount)))

            // 照正解放上覆蓋這一格的板塊
            let p = owner[bestCell]
            guard p >= 0 else { break }
            used[p] = true
            for cell in pieces[p] where cell >= 0 && cell < total { filled[cell] = true }
        }
        return load
    }

    /// 同樣大小的典型判斷量
    static func typicalLoad(gridSize n: Int, pieceCount p: Int) -> Double {
        exp(0.1134 + 1.9095 * log(Double(max(p, 1))) - 0.7451 * log(Double(max(n, 1))))
    }

    /// 結構預估單位（限制在 0.5 ~ 8 單位之間）
    static func expectedUnits(gridSize n: Int, pieces: [[Int]]) -> Double {
        analyze(gridSize: n, pieces: pieces).units
    }

    /// 一次算出判斷量（= 難度點數）與預估單位
    static func analyze(gridSize n: Int, pieces: [[Int]]) -> (load: Double, units: Double) {
        let load = decisionLoad(gridSize: n, pieces: pieces)
        return (load, units(forLoad: load, gridSize: n, pieceCount: pieces.count))
    }

    static func units(forLoad load: Double, gridSize n: Int, pieceCount: Int) -> Double {
        let typical = typicalLoad(gridSize: n, pieceCount: pieceCount)
        guard typical > 0, load > 0 else { return typicalUnits }
        return min(max(typicalUnits * pow(load / typical, exponent), 0.5), 8)
    }

    private static func normalized(_ cells: [(Int, Int)]) -> [(Int, Int)] {
        let minC = cells.map(\.0).min() ?? 0
        let minR = cells.map(\.1).min() ?? 0
        return cells.map { ($0.0 - minC, $0.1 - minR) }
    }
}
