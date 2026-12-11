import SpriteKit
import UIKit

/// 一塊板塊。節點原點 = 板塊外框中心，所以繞中心旋轉的動畫會很自然。
final class PieceNode: SKNode {
    let pieceID: Int
    let animalID: String
    private let fill: SKColor
    private let normalEdge: SKColor
    /// 預排板塊的邊框跟著外觀（淺色／深色）變
    private var edge: SKColor { locked ? Theme.lockedEdge : normalEdge }
    private let hue: Double
    private let brightness: Double
    /// 正解（產生時的方向與位置），提示用
    let solutionCells: [Cell]
    let solutionOrigin: Cell
    var hinted: Bool
    /// 開局預先排好、固定不能動的板塊
    let locked: Bool
    /// 開局旋轉次數（記錄「我的紀錄」用，重玩時照原本角度擺）
    let initialTurns: Int
    private(set) var cells: [Cell]
    private(set) var cellSize: CGFloat = 1

    /// 放在盤面上時，外框左上角對應的格子。nil 表示在上方的待放區。
    var gridOrigin: Cell?
    var traySlot: CGPoint = .zero
    var trayScale: CGFloat = 1

    init(id: Int, state: SavedPiece) {
        pieceID = id
        animalID = state.animalID ?? AnimalRoster.assetNames[((id % AnimalRoster.assetNames.count) + AnimalRoster.assetNames.count) % AnimalRoster.assetNames.count]
        hue = state.hue
        brightness = state.brightness
        solutionCells = PieceShape.normalized(state.solutionCells)
        solutionOrigin = state.solutionOrigin
        hinted = state.hinted
        locked = state.locked
        initialTurns = state.initialTurns
        cells = PieceShape.normalized(state.cells)
        gridOrigin = state.gridOrigin
        if state.locked {
            // 預排板塊：顏色較淡、邊框偏灰，看得出是固定的
            fill = SKColor(hue: CGFloat(hue), saturation: 0.32, brightness: CGFloat(brightness) * 0.72, alpha: 1)
            normalEdge = .clear
        } else {
            fill = SKColor(hue: CGFloat(hue), saturation: 0.58, brightness: CGFloat(brightness), alpha: 1)
            normalEdge = SKColor(hue: CGFloat(hue), saturation: 0.35, brightness: 1, alpha: 1)
        }
        super.init()
    }

    var savedState: SavedPiece {
        SavedPiece(solutionCells: solutionCells, solutionOrigin: solutionOrigin, cells: cells,
                   gridOrigin: gridOrigin, hinted: hinted, hue: hue, brightness: brightness, locked: locked,
                   initialTurns: initialTurns, animalID: animalID)
    }

    /// 是否已經放在正解位置（同方向、同位置）
    var isAtSolution: Bool {
        gridOrigin == solutionOrigin && Set(cells) == Set(solutionCells)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var cols: Int { (cells.map(\.c).max() ?? 0) + 1 }
    var rows: Int { (cells.map(\.r).max() ?? 0) + 1 }
    var isPlaced: Bool { gridOrigin != nil }
    var color: SKColor { fill }

    func rotateCW() {
        cells = PieceShape.rotatedCW(cells)
        rebuild(cellSize: cellSize)
    }

    /// 轉成正解方向並移到正解位置（放棄、看結果時顯示答案用；呼叫的人負責更新盤面占用）
    func snapToSolution() {
        cells = solutionCells
        gridOrigin = solutionOrigin
        rebuild(cellSize: cellSize)
    }

    func rebuild(cellSize s: CGFloat) {
        cellSize = s
        removeAllChildren()
        let path = PieceOutline.path(cells: cells.map { ($0.c, $0.r) }, cellSize: s,
                                     origin: CGPoint(x: -CGFloat(cols) * s / 2, y: CGFloat(rows) * s / 2),
                                     inset: s * 0.035, cornerRadius: s * 0.16)
        let body = SKShapeNode(path: path)
        body.name = "pieceBody"
        body.fillColor = fill
        body.strokeColor = edge
        body.lineWidth = max(1, s * 0.035)
        addChild(body)

        if GameSettings.showAnimalFaces {
            for cell in cells {
                let face = AnimalFaceArtwork.node(animalID: animalID, cellSize: s, locked: locked)
                face.position = localCenter(of: cell)
                addChild(face)
            }
        }
    }

    func localCenter(of cell: Cell) -> CGPoint {
        CGPoint(x: (CGFloat(cell.c) + 0.5 - CGFloat(cols) / 2) * cellSize,
                y: (CGFloat(rows) / 2 - CGFloat(cell.r) - 0.5) * cellSize)
    }

    /// p 為本節點座標。padding > 0 時用外框（加大觸控範圍）判斷，否則只算實際格子。
    func hitTest(local p: CGPoint, padding: CGFloat) -> Bool {
        let halfW = CGFloat(cols) / 2 * cellSize
        let halfH = CGFloat(rows) / 2 * cellSize
        if padding > 0 {
            return abs(p.x) <= halfW + padding && abs(p.y) <= halfH + padding
        }
        let c = Int(floor((p.x + halfW) / cellSize))
        let r = Int(floor((halfH - p.y) / cellSize))
        return cells.contains(Cell(c: c, r: r))
    }
}
