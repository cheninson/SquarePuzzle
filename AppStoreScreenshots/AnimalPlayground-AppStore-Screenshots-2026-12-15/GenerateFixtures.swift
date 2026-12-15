// Compiled with the current production generator, shape helpers and GameConfig.
let palette = [0.44,0.65,0.09,0.015,0.76,0.32,0.54,0.93,0.13,0.60,0.04,0.82,0.24,0.48,0.69]
let specs: [(String,Int,Int,Set<Int>,Double)] = [
    ("normal",7,8,[0,2,4,5],83), ("large",10,12,[0,2,4,6,8,10],137),
    ("easy",5,5,[0,3],0), ("before-start",8,10,[],0)]
var fixtures: [String:Any] = [:]
let config = GameConfig.default
for (name,n,k,placed,elapsed) in specs {
    let stage = config.stages.first { $0.gridSize == n }!
    precondition((stage.minPieces...stage.maxPieces).contains(k))
    let bands = config.bigPieceRule.flatMap { PuzzleGenerator.BigPieceBands(rule:$0,gridSize:n) }
    var solutions = PuzzleGenerator.generate(gridSize:n,pieces:k,minCells:stage.minCells,bigPieces:bands)
    for _ in 0..<20 {
        if bands?.isSatisfied(by:solutions.map { $0.cells.count }) != false { break }
        solutions = PuzzleGenerator.generate(gridSize:n,pieces:k,minCells:stage.minCells,bigPieces:bands)
    }
    precondition(solutions.count == k && solutions.allSatisfy { $0.cells.count >= stage.minCells })
    precondition(bands?.isSatisfied(by:solutions.map { $0.cells.count }) != false)
    let covered = solutions.flatMap { solution in solution.cells.map { Cell(c:$0.c+solution.origin.c,r:$0.r+solution.origin.r) } }
    precondition(covered.count == n*n && Set(covered).count == n*n)
    precondition(covered.allSatisfy { (0..<n).contains($0.c) && (0..<n).contains($0.r) })
    precondition(Set(solutions.map { PieceShape.canonical($0.cells) }).count == k)
    let pieces = solutions.enumerated().map { i,s in
        let turns = name == "easy" || placed.contains(i) ? 0 : (i+1)%4
        return SavedPiece(solutionCells:s.cells,solutionOrigin:s.origin,
            cells:PieceShape.rotated(s.cells,times:turns),gridOrigin:placed.contains(i) ? s.origin : nil,
            hinted:false,hue:palette[i],brightness:0.94,initialTurns:turns)
    }
    fixtures[name] = ["pieces":try JSONSerialization.jsonObject(with:JSONEncoder().encode(pieces)),
                      "elapsed":elapsed,"hintCount":0,"started":name != "before-start"]
    print("Validated current generator: \(name), \(n)×\(n), \(k) pieces, sizes \(solutions.map { $0.cells.count })")
}
try JSONSerialization.data(withJSONObject:fixtures,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
