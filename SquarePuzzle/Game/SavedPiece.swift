import Foundation

/// 一塊板塊的狀態（含正解，用來提示）。
struct SavedPiece: Codable {
    let solutionCells: [Cell]
    let solutionOrigin: Cell
    /// 目前方向的格子
    var cells: [Cell]
    /// 放在盤面上的位置；nil 表示在上方待放區
    var gridOrigin: Cell?
    /// 是否已被提示（盤面上顯示半透明正解位置）
    var hinted: Bool
    let hue: Double
    let brightness: Double
    /// 開局預先排好的板塊：固定在正解位置，不能移動
    var locked: Bool = false
    /// 開局的旋轉（從正解順時針轉 90° 的次數），上傳題庫用
    var initialTurns: Int = 0
    /// Stable asset identifier, randomly assigned once per puzzle and persisted.
    var animalID: String? = nil
}

extension SavedPiece {
    // 舊存檔沒有 locked 欄位，預設 false
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        solutionCells = try c.decode([Cell].self, forKey: .solutionCells)
        solutionOrigin = try c.decode(Cell.self, forKey: .solutionOrigin)
        cells = try c.decode([Cell].self, forKey: .cells)
        gridOrigin = try c.decodeIfPresent(Cell.self, forKey: .gridOrigin)
        hinted = try c.decodeIfPresent(Bool.self, forKey: .hinted) ?? false
        hue = try c.decode(Double.self, forKey: .hue)
        brightness = try c.decode(Double.self, forKey: .brightness)
        locked = try c.decodeIfPresent(Bool.self, forKey: .locked) ?? false
        initialTurns = try c.decodeIfPresent(Int.self, forKey: .initialTurns) ?? 0
        animalID = try c.decodeIfPresent(String.self, forKey: .animalID)
    }
}

