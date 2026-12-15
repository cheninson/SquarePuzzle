import Foundation

/// 題目結構難度分析（不需要玩家資料）。
///
/// 做法：沿著正解模擬玩家放板塊。每一步找「最受限的空格」（能放進去的板塊最少的那一格），
/// 數那一格有幾種放得下的放法（包含錯的、所有旋轉方向），取 log2 加總，得到「判斷量」D。
/// 選擇越多、越需要思考，題目越難。
///
/// 再和同樣大小的「典型判斷量」比較（2026-12-14 重新校正：板塊最少格數（邊長 − 4）＋大板塊規則
/// （6×6 · 9 塊除外）之後，用 7,200 道模擬題目（24 關 × 300 題）擬合；每種方格大小各自一個常數，板塊數共用指數）：
///   D_typ = e^a(邊長) × 板塊數^1.969      a：5→−1.2384、6→−1.3163、7→−1.4466、8→−1.5855、9→−1.7026、10→−1.8343
///   結構預估單位 = 2.0 × (D / D_typ)^2.15      （1 單位 = 邊長 × 板塊數 秒）
/// 另外 3,600 道題目驗證的分布：★1 6%、★2 16%、★3 50%、★4 28%、★5 1%，每種方格大小都差不多。
/// 2026-12-15 每個方格拿掉最後一關（剩 18 關）：常數沿用（各關殘差都很小），剩下的關卡分布約 ★1 7%、★2 16%、★3 48%、★4 29%、★5 1%。
/// （只有最少格數、沒有大板塊規則時的常數：a 5→−1.0904 … 10→−1.6727、板塊數指數 1.903、指數 2.1。）
/// （舊版沒有最少格數：D_typ = e^0.1134 × 板塊數^1.9095 × 邊長^-0.7451、指數 2.5；
///   套在新題目上 10×10 會偏簡單（★1 14%）、6×6 偏難（★4 38%），所以重新校正。）
/// 改了 stages 的 minCells、板塊數範圍或 bigPieceRule，這組常數要重新擬合。
///
/// 純計算、只用 Int，可以在背景執行緒跑（nonisolated）。
nonisolated enum StructureAnalyzer {
    /// 典型題目的預估單位（落在 ★3）
    static let typicalUnits = 2.0
    static let exponent = 2.15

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

    /// 各方格大小的常數 a（擬合結果）
    private static let loadIntercepts: [Int: Double] = [
        5: -1.2384, 6: -1.3163, 7: -1.4466, 8: -1.5855, 9: -1.7026, 10: -1.8343,
    ]
    static let pieceExponent = 1.969

    /// 同樣大小的典型判斷量（表裡沒有的方格大小：照 5～10 的趨勢，每大 1 格約 −0.119）
    static func typicalLoad(gridSize n: Int, pieceCount p: Int) -> Double {
        let a = loadIntercepts[n] ?? (-1.2384 - 0.1192 * Double(n - 5))
        return exp(a + pieceExponent * log(Double(max(p, 1))))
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
