//
//  GameEngine.swift
//  Match3
//
//  Created by nison chen on 2026/1/6.
//

import Foundation
import UIKit

// MARK: - Model

struct Pos: Hashable, Codable {
    let r: Int
    let c: Int
}

enum TileKind: CaseIterable, Codable {
    case heart, diamond, leaf, star, drop, bolt

    var systemImageName: String {
        switch self {
        case .heart:   return "heart.fill"
        case .diamond: return "suit.diamond.fill"
        case .leaf:    return "leaf.fill"
        case .star:    return "star.fill"
        case .drop:    return "drop.fill"
        case .bolt:    return "bolt.fill"
        }
    }
}

struct Tile: Hashable, Codable {
    let id: UUID
    var kind: TileKind
    var isSpecial: Bool

    init(kind: TileKind, isSpecial: Bool = false) {
        self.id = UUID()
        self.kind = kind
        self.isSpecial = isSpecial
    }
}

// MARK: - Engine

final class GameEngine {
    let rows = 6
    let cols = 6

    private(set) var grid: [[Tile?]] = []
    private var dirtyRows: Set<Int> = []
    private var dirtyCols: Set<Int> = []
    
    
    private(set) var level: Int = 1
    private(set) var score: Int = 0
    private(set) var goal: Int = 20000
    private(set) var moves: Int = 15
    private(set) var bestScore: Int = 0
    private let bestScoreKey = "Match3BestScore"

    /// 嵌入其他 App（動物拼拼）時才會設定：
    /// - onGameOver：一局結束（時間到），回報這局的總分（排行榜用）
    /// - onExit：遊戲裡的返回鍵／結果頁的返回，離開這款遊戲（也代表沒有 Match3 首頁、會存殘局）
    /// 打發時間平台不設定，行為維持原樣。
    var onGameOver: ((Int) -> Void)?
    var onExit: (() -> Void)?
    /// 嵌入時左上角改成外層 App 樣式的按鈕（例如「☰ 主畫面」），並拿掉右上角的設定
    var homeButtonTitle: String?
    /// 不限時（簡單模式）：沒有倒數、不會時間到，只要過關就一直往下玩
    var isUntimed = false
    /// 右上角「？」新手教學：外層提供說明頁（參數是關閉時要呼叫的 closure）；nil 就不顯示按鈕
    /// 「尋找」一局可以用幾次（nil = 不限）。換關不會重置，開新局（第 1 關）才重置
    var searchLimit: Int?
    private(set) var searchesLeft: Int?

    /// 用掉一次尋找；沒有次數了回傳 false
    func useSearch() -> Bool {
        guard let left = searchesLeft else { return true }   // 不限次數
        guard left > 0 else { return false }
        searchesLeft = left - 1
        return true
    }

    var makeHelpPage: (@MainActor (_ onClose: @escaping @MainActor () -> Void) -> UIViewController)?
    var helpButtonTitle = "？"

    /// 外層 App 提供的圖示圖片（例如動物頭貼）。至少要有 6 張才會使用，否則用內建的 SF Symbols。
    var artworkImages: [UIImage] = []
    /// 這一關每種圖示用第幾張圖（依 TileKind.allCases 的順序）；每關開始重新隨機挑
    private(set) var artworkIndices: [Int] = []

    private var usesArtwork: Bool { artworkImages.count >= TileKind.allCases.count }

    /// 這種圖示目前的圖片；nil 代表用內建的 SF Symbol
    func artwork(for kind: TileKind) -> UIImage? {
        guard usesArtwork,
              let slot = TileKind.allCases.firstIndex(of: kind),
              slot < artworkIndices.count,
              artworkIndices[slot] < artworkImages.count else { return nil }
        return artworkImages[artworkIndices[slot]]
    }

    /// 每關隨機挑 6 張不同的圖；張數夠的話，盡量不跟上一關重複
    private func pickArtworkForLevel() {
        guard usesArtwork else {
            artworkIndices = []
            return
        }
        let needed = TileKind.allCases.count
        let previous = Set(artworkIndices)
        var fresh = (0..<artworkImages.count).filter { !previous.contains($0) }.shuffled()
        if fresh.count < needed {
            fresh += previous.shuffled()
        }
        artworkIndices = Array(fresh.prefix(needed))
    }
    private(set) var targetCount: Int = 3
    private var clearedCounts: [TileKind: Int] = [:]

    private var swapsSinceSpecial: Int = 0
    private var nextSpecialThreshold: Int = 2
    private var specialPosition: Pos? = nil
    private var pendingSpecialSpawn: Bool = false
    private var rng = SeededGenerator(seed: 0x123456789ABCDEF)
    
    // Booster counts (你可接 UI)
    var hammerCount: Int = 3
    var rocketCount: Int = 1
    var shuffleCount: Int = 0
    var bombCount: Int = 5
    
    init() {
        let stored = UserDefaults.standard.integer(forKey: bestScoreKey)
        if stored > 0 {
            bestScore = stored
        }
        reseedRandomGenerator(level: level)
    }

    private func markDirty(row: Int) {
        guard row >= 0 && row < rows else { return }
        dirtyRows.insert(row)
    }

    private func markDirty(col: Int) {
        guard col >= 0 && col < cols else { return }
        dirtyCols.insert(col)
    }

    private func markDirty(at pos: Pos) {
        markDirty(row: pos.r)
        markDirty(col: pos.c)
    }

    private func markDirty<S: Sequence>(positions: S) where S.Element == Pos {
        for p in positions { markDirty(at: p) }
    }

    private func markDirtyRows<S: Sequence>(_ rows: S) where S.Element == Int {
        for r in rows { markDirty(row: r) }
    }

    private func markDirtyCols<S: Sequence>(_ cols: S) where S.Element == Int {
        for c in cols { markDirty(col: c) }
    }

    private func markWholeBoardDirty() {
        dirtyRows = Set(0..<rows)
        dirtyCols = Set(0..<cols)
    }

    private func setTile(_ tile: Tile?, at pos: Pos) {
        grid[pos.r][pos.c] = tile
        markDirty(at: pos)
    }

    private func reseedRandomGenerator(level: Int) {
        rng = SeededGenerator(seed: seedValue(for: level))
    }

    private func seedValue(for level: Int) -> UInt64 {
        var x = UInt64(bitPattern: Int64(level))
        x &+= 0x9E3779B97F4A7C15
        x ^= x >> 30
        x &*= 0xBF58476D1CE4E5B9
        x ^= x >> 27
        x &*= 0x94D049BB133111EB
        x ^= x >> 31
        return x == 0 ? 0x123456789ABCDEF : x
    }

    private func randomInt(in range: ClosedRange<Int>) -> Int {
        let span = range.upperBound - range.lowerBound + 1
        guard span > 0 else { return range.lowerBound }
        let value = Int(rng.next() % UInt64(span))
        return range.lowerBound + value
    }

    private func randomKind() -> TileKind {
        let idx = Int(rng.next() % UInt64(TileKind.allCases.count))
        return TileKind.allCases[idx]
    }

    func startNewGame(level: Int) {
        self.level = level
        if level == 1 {
            self.score = 0
            self.searchesLeft = searchLimit   // 新的一局才重置尋找次數
        }
        reseedRandomGenerator(level: level)
        self.goal = 20000 + (level - 1) * 500
        self.moves = 15
        self.grid = makeInitialBoardAvoidingAutoMatches()
        markWholeBoardDirty()
        self.swapsSinceSpecial = 0
        self.nextSpecialThreshold = randomInt(in: 2...2)
        self.specialPosition = nil
        self.pendingSpecialSpawn = false
        self.targetCount = max(3, 3 + (level - 1))
        self.clearedCounts = [:]
        pickArtworkForLevel()   // 每關換一組圖示（不影響盤面亂數）
        updateBestScoreIfNeeded()
    }
    
    // MARK: - 殘局存檔（嵌入動物拼拼時使用）

    /// 一局進行中的完整盤面狀態
    struct State: Codable {
        var level: Int
        var score: Int
        var goal: Int
        var moves: Int
        var targetCount: Int
        var clearedCounts: [TileKind: Int]
        var grid: [[Tile?]]
        var swapsSinceSpecial: Int
        var nextSpecialThreshold: Int
        var specialPosition: Pos?
        var pendingSpecialSpawn: Bool
        var rngState: UInt64
        /// 這一關用的圖示圖片（舊存檔沒有，還原時重新挑）
        var artworkIndices: [Int]?
        /// 剩下的尋找次數（舊存檔沒有，還原時給滿）
        var searchesLeft: Int?
    }

    func snapshot() -> State {
        State(level: level, score: score, goal: goal, moves: moves, targetCount: targetCount,
              clearedCounts: clearedCounts, grid: grid, swapsSinceSpecial: swapsSinceSpecial,
              nextSpecialThreshold: nextSpecialThreshold, specialPosition: specialPosition,
              pendingSpecialSpawn: pendingSpecialSpawn, rngState: rng.currentState,
              artworkIndices: artworkIndices, searchesLeft: searchesLeft)
    }

    /// 還原存檔；盤面大小不對（存檔壞掉）回傳 false
    @discardableResult
    func restore(_ state: State) -> Bool {
        guard state.grid.count == rows, state.grid.allSatisfy({ $0.count == cols }) else { return false }
        level = state.level
        score = state.score
        goal = state.goal
        moves = state.moves
        targetCount = state.targetCount
        clearedCounts = state.clearedCounts
        grid = state.grid
        swapsSinceSpecial = state.swapsSinceSpecial
        nextSpecialThreshold = state.nextSpecialThreshold
        specialPosition = state.specialPosition
        pendingSpecialSpawn = state.pendingSpecialSpawn
        rng = SeededGenerator(restoring: state.rngState)
        // 尋找次數：有限制時用存檔裡剩下的（沒有就給滿），不限次數就維持不限
        searchesLeft = searchLimit.map { limit in min(state.searchesLeft ?? limit, limit) }
        // 圖示：用存檔裡那一組；沒有或對不上（圖片數量變了）就重新挑
        if let saved = state.artworkIndices, saved.count == TileKind.allCases.count,
           Set(saved).count == saved.count, saved.allSatisfy({ $0 >= 0 && $0 < artworkImages.count }) {
            artworkIndices = saved
        } else {
            artworkIndices = []
            pickArtworkForLevel()
        }
        markWholeBoardDirty()
        return true
    }

    func tile(at p: Pos) -> Tile? { grid[p.r][p.c] }
    func isValid(_ p: Pos) -> Bool {
        p.r >= 0 && p.r < rows && p.c >= 0 && p.c < cols
    }

    func swapTiles(_ a: Pos, _ b: Pos) {
        guard isValid(a), isValid(b) else { return }   // ✅ 防爆

        let tmp = grid[a.r][a.c]
        grid[a.r][a.c] = grid[b.r][b.c]
        grid[b.r][b.c] = tmp
        markDirty(at: a)
        markDirty(at: b)

        if specialPosition == a {
            specialPosition = b
        } else if specialPosition == b {
            specialPosition = a
        }
    }

    func canSwap(_ a: Pos, _ b: Pos) -> Bool {
        guard isValid(a), isValid(b) else { return false }  // ✅ 防爆
        return abs(a.r - b.r) + abs(a.c - b.c) == 1
    }

    /// 標準三消：只有「成功造成連線的交換」才消耗步數
    @discardableResult
    func consumeMove() -> Bool {
        guard moves > 0 else { return false }
        moves -= 1
        return true
    }


    func registerSwapAttempt() {
        guard specialPosition == nil else { return }
        swapsSinceSpecial += 1
        if !pendingSpecialSpawn, swapsSinceSpecial >= nextSpecialThreshold {
            pendingSpecialSpawn = true
            swapsSinceSpecial = 0
            nextSpecialThreshold = randomInt(in: 2...2)
        }
    }

    func clearSpecialFlag(at pos: Pos) {
        if specialPosition == pos {
            specialPosition = nil
        }
    }

    func currentSpecialPosition() -> Pos? {
        specialPosition
    }

    func positionsForSpecialActivation(targetKind: TileKind) -> Set<Pos> {
        var result: Set<Pos> = []
        for r in 0..<rows {
            for c in 0..<cols {
                guard let tile = grid[r][c] else { continue }
                if tile.isSpecial || tile.kind == targetKind {
                    result.insert(Pos(r: r, c: c))
                }
            }
        }
        return result
    }
    /// 只做「找 match」不做消除（讓 VC 控制動畫節奏）
    func findAllMatches() -> Set<Pos> {
        var result: Set<Pos> = []
        let rowsToCheck = dirtyRows.isEmpty ? Array(0..<rows) : Array(dirtyRows).sorted()
        let colsToCheck = dirtyCols.isEmpty ? Array(0..<cols) : Array(dirtyCols).sorted()

        // Horizontal
        for r in rowsToCheck {
            var start = 0
            while start < cols {
                guard let tile = grid[r][start], !tile.isSpecial else { start += 1; continue }
                let k = tile.kind
                var end = start + 1
                while end < cols, let t = grid[r][end], !t.isSpecial, t.kind == k { end += 1 }
                if end - start >= 3 {
                    for c in start..<end { result.insert(Pos(r: r, c: c)) }
                }
                start = end
            }
        }

        // Vertical
        for c in colsToCheck {
            var start = 0
            while start < rows {
                guard let tile = grid[start][c], !tile.isSpecial else { start += 1; continue }
                let k = tile.kind
                var end = start + 1
                while end < rows, let t = grid[end][c], !t.isSpecial, t.kind == k { end += 1 }
                if end - start >= 3 {
                    for r in start..<end { result.insert(Pos(r: r, c: c)) }
                }
                start = end
            }
        }

        dirtyRows.removeAll()
        dirtyCols.removeAll()
        return result
    }

    struct FallMove {
       let tile: Tile
       let from: Pos
       let to: Pos
    }
    func clearGravityAndSpawn(matches: Set<Pos>) -> (fallMoves: [FallMove], spawnMoves: [SpawnMove], clearedCount: Int) {
        guard !matches.isEmpty else { return ([], [], 0) }

        score += matches.count * 120
        updateBestScoreIfNeeded()

        // 1) clear -> nil
        for p in matches {
            if grid[p.r][p.c]?.isSpecial == true {
                clearSpecialFlag(at: p)
            }
            setTile(nil, at: p)
        }

        // 2) gravity
        var fallMoves: [FallMove] = []
        applyGravity(fallMoves: &fallMoves)

        // 3) spawn into remaining nils
        var spawnMoves: [SpawnMove] = []
        var specialAssigned = false

        for c in 0..<cols {
            var empties: [Pos] = []
            for r in 0..<rows where grid[r][c] == nil {
                empties.append(Pos(r: r, c: c))
            }
            guard !empties.isEmpty else { continue }

            let count = empties.count
            for (i, p) in empties.enumerated() {
                var tile = Tile(kind: randomKind())
                if pendingSpecialSpawn, !specialAssigned {
                    tile = Tile(kind: tile.kind, isSpecial: true)
                    specialPosition = p
                    pendingSpecialSpawn = false
                    specialAssigned = true
                }
                setTile(tile, at: p)

                // count=3 時：最上面那顆 offset=3，最下面 offset=1
                let offset = count - i
                spawnMoves.append(SpawnMove(tile: tile, to: p, spawnOffsetRows: offset))
            }
        }

        return (fallMoves, spawnMoves, matches.count)
    }

    // MARK: - Phase 1: clear + gravity only (NO spawn)
    func clearAndGravity(matches: Set<Pos>) -> (fallMoves: [FallMove], clearedCount: Int) {
        guard !matches.isEmpty else { return ([], 0) }

        // score 先加（或你想等動畫完再加也可）
        score += matches.count * 120
        updateBestScoreIfNeeded()

        // 1) clear -> nil
        for p in matches {
            if grid[p.r][p.c]?.isSpecial == true {
                clearSpecialFlag(at: p)
            }
            setTile(nil, at: p)
        }

        // 2) gravity
        var fallMoves: [FallMove] = []
        applyGravity(fallMoves: &fallMoves)

        return (fallMoves, matches.count)
    }

    // MARK: - Phase 2: spawn into remaining nils
    func spawnNewTiles() -> [SpawnMove] {
        var spawnMoves: [SpawnMove] = []

        var specialAssigned = false

        for c in 0..<cols {
            // 找這欄剩下的 nil（一定都在上面）
            var empties: [Pos] = []
            for r in 0..<rows where grid[r][c] == nil {
                empties.append(Pos(r: r, c: c))
            }
            guard !empties.isEmpty else { continue }

            let count = empties.count
            for (i, p) in empties.enumerated() {
                var tile = Tile(kind: randomKind())
                if pendingSpecialSpawn, !specialAssigned {
                    tile = Tile(kind: tile.kind, isSpecial: true)
                    specialPosition = p
                    pendingSpecialSpawn = false
                    specialAssigned = true
                }
                setTile(tile, at: p)
                let offset = count - i
                spawnMoves.append(SpawnMove(tile: tile, to: p, spawnOffsetRows: offset))
            }
        }

        return spawnMoves
    }
    private func applyGravity(fallMoves: inout [FallMove]) {
        var columnBuffer: [(tile: Tile, fromRow: Int)] = []
        columnBuffer.reserveCapacity(rows)

        for c in 0..<cols {
            columnBuffer.removeAll(keepingCapacity: true)

            for r in stride(from: rows - 1, through: 0, by: -1) {
                if let t = grid[r][c] {
                    columnBuffer.append((t, r))
                }
            }

            var writeRow = rows - 1
            for entry in columnBuffer {
                if entry.fromRow != writeRow {
                    grid[writeRow][c] = entry.tile
                    grid[entry.fromRow][c] = nil
                    markDirty(row: writeRow)
                    markDirty(row: entry.fromRow)
                    markDirty(col: c)
                    fallMoves.append(FallMove(tile: entry.tile,
                                              from: Pos(r: entry.fromRow, c: c),
                                              to: Pos(r: writeRow, c: c)))
                }
                if entry.tile.isSpecial {
                    specialPosition = Pos(r: writeRow, c: c)
                }
                writeRow -= 1
            }

            while writeRow >= 0 {
                if grid[writeRow][c] != nil {
                    grid[writeRow][c] = nil
                    markDirty(row: writeRow)
                    markDirty(col: c)
                }
                writeRow -= 1
            }
        }
    }


    /// Returns: (didMatch, matchedPositions)
    func trySwapAndResolve(_ a: Pos, _ b: Pos) -> (Bool, Set<Pos>) {
        guard moves > 0 else { return (false, []) }
        guard canSwap(a, b) else { return (false, []) }

        moves -= 1
        swapTiles(a, b)

        let matches = findAllMatches()
        if matches.isEmpty {
            swapTiles(a, b) // swap back
            return (false, [])
        }

        resolveLoop()
        return (true, matches)
    }

    
    func isGameOver() -> Bool {
        moves <= 0 || score >= goal
    }
    
    func starCount() -> Int {
        if score >= goal { return 3 }
        if score >= Int(Double(goal) * 0.75) { return 2 }
        if score >= Int(Double(goal) * 0.5) { return 1 }
        return 0
    }
    
    // MARK: - Resolve
    
    private func resolveLoop() {
        while true {
            let matches = findAllMatches()
            if matches.isEmpty { break }
            _ = clearGravityAndSpawn(matches: matches)
        }
    }
    
    // MARK: - Board gen

    private func makeInitialBoardAvoidingAutoMatches() -> [[Tile?]] {
        let maxAttempts = 200
        var attempt = 0

        while true {
            var board = Array(repeating: Array<Tile?>(repeating: nil, count: cols), count: rows)

            for r in 0..<rows {
                for c in 0..<cols {
                    var k = randomKind()
                    var safety = 0
                    while createsMatchAtSpawn(board: board, r: r, c: c, kind: k), safety < 30 {
                        k = randomKind()
                        safety += 1
                    }
                    board[r][c] = Tile(kind: k)
                }
            }

            if boardHasPotentialSwap(board) {
                return board
            }

            attempt += 1
            if attempt >= maxAttempts {
                return board
            }
        }
    }
    
    private func createsMatchAtSpawn(board: [[Tile?]], r: Int, c: Int, kind: TileKind) -> Bool {
        if c >= 2, board[r][c-1]?.kind == kind, board[r][c-2]?.kind == kind { return true }
        if r >= 2, board[r-1][c]?.kind == kind, board[r-2][c]?.kind == kind { return true }
        return false
    }

    private func boardHasPotentialSwap(_ board: [[Tile?]]) -> Bool {
        for r in 0..<rows {
            for c in 0..<cols {
                if c + 1 < cols, boardWouldCreateMatchAfterSwap(board, Pos(r: r, c: c), Pos(r: r, c: c + 1)) {
                    return true
                }
                if r + 1 < rows, boardWouldCreateMatchAfterSwap(board, Pos(r: r, c: c), Pos(r: r + 1, c: c)) {
                    return true
                }
            }
        }
        return false
    }

    private func boardWouldCreateMatchAfterSwap(_ board: [[Tile?]], _ a: Pos, _ b: Pos) -> Bool {
        var temp = board
        let t = temp[a.r][a.c]
        temp[a.r][a.c] = temp[b.r][b.c]
        temp[b.r][b.c] = t
        return hasAnyMatch(in: temp)
    }

    func applyResolvedBoard(newGrid: [[Tile?]],
                            scoreDelta: Int,
                            specialPos: Pos?,
                            pendingSpecialSpawnAfter: Bool,
                            dirtyRows: Set<Int>,
                            dirtyCols: Set<Int>) {
        grid = newGrid
        score += scoreDelta
        updateBestScoreIfNeeded()
        specialPosition = specialPos
        pendingSpecialSpawn = pendingSpecialSpawnAfter
        markDirtyRows(dirtyRows)
        markDirtyCols(dirtyCols)
    }

    func recordClearedTiles(_ positions: Set<Pos>) {
        for p in positions {
            if let tile = grid[p.r][p.c] {
                clearedCounts[tile.kind, default: 0] += 1
            }
        }
    }

    func clearedCount(for kind: TileKind) -> Int {
        clearedCounts[kind, default: 0]
    }

    func hasMetTargets() -> Bool {
        TileKind.allCases.allSatisfy { clearedCount(for: $0) >= targetCount }
    }

    private func updateBestScoreIfNeeded() {
        if score > bestScore {
            bestScore = score
            UserDefaults.standard.set(bestScore, forKey: bestScoreKey)
        }
    }

    func clearedKinds() -> [TileKind] {
        TileKind.allCases.filter { clearedCount(for: $0) > 0 }
    }
}
extension GameEngine {
    struct SpawnMove {
        let tile: Tile
        let to: Pos
        let spawnOffsetRows: Int   // 從上面第幾格高度開始掉（1 表示從上面 1 格）
    }
    
    func previewFallMoves(matches: Set<Pos>) -> [FallMove] {
        guard !matches.isEmpty else { return [] }
        
        var temp = grid
        for p in matches {
            temp[p.r][p.c] = nil
        }
        
        var fallMoves: [FallMove] = []
        var columnBuffer: [(tile: Tile, fromRow: Int)] = []
        columnBuffer.reserveCapacity(rows)
        for c in 0..<cols {
            columnBuffer.removeAll(keepingCapacity: true)
            for r in stride(from: rows - 1, through: 0, by: -1) {
                if let t = temp[r][c] {
                    columnBuffer.append((t, r))
                }
            }

            var writeRow = rows - 1
            for entry in columnBuffer {
                if entry.fromRow != writeRow {
                    temp[writeRow][c] = entry.tile
                    temp[entry.fromRow][c] = nil
                    fallMoves.append(FallMove(tile: entry.tile,
                                              from: Pos(r: entry.fromRow, c: c),
                                              to: Pos(r: writeRow, c: c)))
                }
                writeRow -= 1
            }

            while writeRow >= 0 {
                if temp[writeRow][c] != nil {
                    temp[writeRow][c] = nil
                }
                writeRow -= 1
            }
        }
        
        return fallMoves
    }
}
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    /// 存檔用：目前的內部狀態（還原後接下來出現的圖示跟存檔前一樣）
    var currentState: UInt64 { state }

    init(restoring state: UInt64) {
        self.state = state
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var result = state
        result = (result ^ (result >> 30)) &* 0xBF58476D1CE4E5B9
        result = (result ^ (result >> 27)) &* 0x94D049BB133111EB
        result = result ^ (result >> 31)
        return result
    }
}
extension GameEngine {

    /// 回傳：目前盤面上，有幾個「相鄰交換」會立刻產生 >=3 的橫/直連線
    func countPotentialMatchSwaps() -> Int {
        var count = 0

        for r in 0..<rows {
            for c in 0..<cols {
                let p = Pos(r: r, c: c)

                // 只檢查右、下，避免同一對算兩次
                if c + 1 < cols {
                    let q = Pos(r: r, c: c + 1)
                    if wouldCreateMatchAfterSwap(p, q) { count += 1 }
                }
                if r + 1 < rows {
                    let q = Pos(r: r + 1, c: c)
                    if wouldCreateMatchAfterSwap(p, q) { count += 1 }
                }
            }
        }
        return count
    }

    func positionsForPotentialMatchSwaps() -> Set<Pos> {
        var result: Set<Pos> = []

        for r in 0..<rows {
            for c in 0..<cols {
                let p = Pos(r: r, c: c)

                if c + 1 < cols {
                    let q = Pos(r: r, c: c + 1)
                    if wouldCreateMatchAfterSwap(p, q) {
                        result.insert(p)
                        result.insert(q)
                    }
                }
                if r + 1 < rows {
                    let q = Pos(r: r + 1, c: c)
                    if wouldCreateMatchAfterSwap(p, q) {
                        result.insert(p)
                        result.insert(q)
                    }
                }
            }
        }
        return result
    }

    private func wouldCreateMatchAfterSwap(_ a: Pos, _ b: Pos) -> Bool {
        guard canSwap(a, b) else { return false }

        var temp = grid
        let t = temp[a.r][a.c]
        temp[a.r][a.c] = temp[b.r][b.c]
        temp[b.r][b.c] = t

        return hasAnyMatch(in: temp)
    }

    /// 只要盤面中存在任一條 >=3 的直/橫連線就回 true（忽略 special）
    private func hasAnyMatch(in g: [[Tile?]]) -> Bool {
        // Horizontal
        for r in 0..<rows {
            var start = 0
            while start < cols {
                guard let tile = g[r][start], tile.isSpecial == false else { start += 1; continue }
                let k = tile.kind
                var end = start + 1
                while end < cols,
                      let t = g[r][end],
                      t.isSpecial == false,
                      t.kind == k {
                    end += 1
                }
                if end - start >= 3 { return true }
                start = end
            }
        }

        // Vertical
        for c in 0..<cols {
            var start = 0
            while start < rows {
                guard let tile = g[start][c], tile.isSpecial == false else { start += 1; continue }
                let k = tile.kind
                var end = start + 1
                while end < rows,
                      let t = g[end][c],
                      t.isSpecial == false,
                      t.kind == k {
                    end += 1
                }
                if end - start >= 3 { return true }
                start = end
            }
        }

        return false
    }
}
// MARK: - Shuffle / No-move handling
extension GameEngine {

    /// 重新洗牌：把目前盤面上的 tile（含 special）打散重排。
    /// - Returns: 是否成功找到「沒有立即連線」且「至少有一個可形成連線的交換」的盤面。
    @discardableResult
    func reshuffleUntilPlayable(maxTries: Int = 300) -> Bool {
        // 收集目前所有 tiles（一般情況不會有 nil，但消除動畫中可能會有）
        var tiles: [Tile] = []
        tiles.reserveCapacity(rows * cols)
        for r in 0..<rows {
            for c in 0..<cols {
                if let t = grid[r][c] { tiles.append(t) }
            }
        }
        guard tiles.count == rows * cols else {
            // 盤面還在「有洞」狀態，不適合洗牌
            return false
        }

        // 嘗試多次，找出：無立即 match 且 有可行一步
        for _ in 0..<maxTries {
            tiles.shuffle(using: &rng)

            var idx = 0
            for r in 0..<rows {
                for c in 0..<cols {
                    grid[r][c] = tiles[idx]
                    idx += 1
                }
            }
            markWholeBoardDirty()

            // 更新 special 位置（盤面最多一顆 special；若你將來允許多顆，可以改成集合）
            specialPosition = nil
            for r in 0..<rows {
                for c in 0..<cols {
                    if grid[r][c]?.isSpecial == true {
                        specialPosition = Pos(r: r, c: c)
                        break
                    }
                }
                if specialPosition != nil { break }
            }

            // 條件：不能一洗就自動連線，也不能完全沒招
            if findAllMatches().isEmpty, countPotentialMatchSwaps() > 0 {
                return true
            }
        }
        return false
    }
    func previewClearGravityAndSpawn(matches: Set<Pos>)
    -> (newGrid: [[Tile?]],
        fallMoves: [FallMove],
        spawnMoves: [SpawnMove],
        scoreDelta: Int,
        newSpecialPos: Pos?,
        pendingSpecialSpawnAfter: Bool,
        dirtyRows: Set<Int>,
        dirtyCols: Set<Int>) {


        // 用 tempGrid 做所有運算，不碰 engine.grid
        var temp = grid
        var tempSpecialPos = specialPosition
        var fallMoves: [FallMove] = []
        var spawnMoves: [SpawnMove] = []
        var dirtyRows: Set<Int> = []
        var dirtyCols: Set<Int> = []
        func track(_ pos: Pos) {
            dirtyRows.insert(pos.r)
            dirtyCols.insert(pos.c)
        }
        
        // ✅ 用 local 狀態，不要直接改 engine 的 pending/specialPosition
        var pending = pendingSpecialSpawn
        var specialPos: Pos? = specialPosition
        var specialAssigned = false

        // 計分先算 delta，最後動畫完成再加到 score
        let scoreDelta = matches.count * 120
        let predictedScore = score + scoreDelta
        let predictedBest = max(bestScore, predictedScore)

        // 1) clear -> nil
        for p in matches {
            // 如果你有 clearSpecialFlag 的副作用，這裡要用「不改 engine 狀態」的方式處理
            temp[p.r][p.c] = nil
            if tempSpecialPos == p { tempSpecialPos = nil }
            track(p)
        }

        // 2) gravity
        var columnBuffer: [(tile: Tile, fromRow: Int)] = []
        columnBuffer.reserveCapacity(rows)

        for c in 0..<cols {
            columnBuffer.removeAll(keepingCapacity: true)
            for r in stride(from: rows - 1, through: 0, by: -1) {
                if let t = temp[r][c] {
                    columnBuffer.append((t, r))
                }
            }

            var writeRow = rows - 1
            for entry in columnBuffer {
                if entry.fromRow != writeRow {
                    temp[writeRow][c] = entry.tile
                    temp[entry.fromRow][c] = nil
                    fallMoves.append(FallMove(tile: entry.tile,
                                              from: Pos(r: entry.fromRow, c: c),
                                              to: Pos(r: writeRow, c: c)))
                    track(Pos(r: entry.fromRow, c: c))
                    track(Pos(r: writeRow, c: c))
                    dirtyCols.insert(c)
                }
                if entry.tile.isSpecial { tempSpecialPos = Pos(r: writeRow, c: c) }
                writeRow -= 1
            }

            while writeRow >= 0 {
                if temp[writeRow][c] != nil {
                    temp[writeRow][c] = nil
                    track(Pos(r: writeRow, c: c))
                    dirtyCols.insert(c)
                }
                writeRow -= 1
            }
        }

        // 3) spawn：把 temp 裡 nil 的位置補滿，並記 spawnMoves
        // 這段直接把你原本 clearGravityAndSpawn 的 spawn 迴圈搬過來，但操作 temp 而不是 grid
        for c in 0..<cols {
            var empties: [Pos] = []
            for r in 0..<rows where temp[r][c] == nil {
                empties.append(Pos(r: r, c: c))
            }
            guard !empties.isEmpty else { continue }

            let count = empties.count
            for (i, p) in empties.enumerated() {
                var tile = Tile(kind: randomKind())

                // ✅ 把你舊邏輯搬來：pending 時，第一顆生成的變 special，並關掉 pending
                if pending, !specialAssigned {
                    tile = Tile(kind: tile.kind, isSpecial: true)
                    specialPos = p
                    pending = false
                    specialAssigned = true
                }

                temp[p.r][p.c] = tile
                let offset = count - i
                spawnMoves.append(SpawnMove(tile: tile, to: p, spawnOffsetRows: offset))
                track(p)
            }
        }
        let finalSpecialPos = specialAssigned ? specialPos : tempSpecialPos
        return (temp, fallMoves, spawnMoves, scoreDelta, finalSpecialPos, pending, dirtyRows, dirtyCols)

//        return (temp, fallMoves, spawnMoves, matches.count, scoreDelta, predictedBest, tempSpecialPos)
    }

}
extension GameEngine {
    /// 只檢查在交換兩格後，究竟會造成哪些連線（不改變 engine.grid）
    func findMatchesAfterSwap(_ a: Pos, _ b: Pos) -> Set<Pos> {
        guard canSwap(a, b) else { return [] }

        // create a small accessor that treats a and b as swapped without copying the grid
        func tileAt(_ r: Int, _ c: Int) -> Tile? {
            if r == a.r && c == a.c { return grid[b.r][b.c] }
            if r == b.r && c == b.c { return grid[a.r][a.c] }
            return grid[r][c]
        }

        func matchesAt(_ p: Pos) -> Set<Pos> {
            var res = Set<Pos>()
            guard let tile = tileAt(p.r, p.c), tile.isSpecial == false else { return res }
            let k = tile.kind

            // horizontal
            var left = p.c
            while left - 1 >= 0, let lt = tileAt(p.r, left - 1), lt.isSpecial == false, lt.kind == k {
                left -= 1
            }
            var right = p.c
            while right + 1 < cols, let rt = tileAt(p.r, right + 1), rt.isSpecial == false, rt.kind == k {
                right += 1
            }
            if right - left + 1 >= 3 {
                for c in left...right { res.insert(Pos(r: p.r, c: c)) }
            }

            // vertical
            var top = p.r
            while top - 1 >= 0, let tt = tileAt(top - 1, p.c), tt.isSpecial == false, tt.kind == k {
                top -= 1
            }
            var bottom = p.r
            while bottom + 1 < rows, let bt = tileAt(bottom + 1, p.c), bt.isSpecial == false, bt.kind == k {
                bottom += 1
            }
            if bottom - top + 1 >= 3 {
                for r in top...bottom { res.insert(Pos(r: r, c: p.c)) }
            }

            return res
        }

        var result = Set<Pos>()
        result.formUnion(matchesAt(a))
        result.formUnion(matchesAt(b))
        return result
    }
}
