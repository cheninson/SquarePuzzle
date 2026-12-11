import Foundation

@main
struct AnimalRosterTests {
    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    static func main() throws {
        let names = AnimalRoster.assetNames
        precondition(names.count == 15 && Set(names).count == 15)
        var arrangements = Set<String>()
        for seed in 1...128 {
            var random = Seeded(state: UInt64(seed))
            let assigned = AnimalRoster.assignments(existing: Array(repeating: nil, count: 15), using: &random)
            precondition(Set(assigned) == Set(names), "A fifteen-piece puzzle must contain fifteen different animals")
            arrangements.insert(assigned.joined(separator: ","))
            let before = random.state
            let resumed = AnimalRoster.assignments(existing: assigned.map(Optional.some), using: &random)
            precondition(resumed == assigned && random.state == before, "Resuming must not reroll existing characters")
        }
        precondition(arrangements.count > 1, "New puzzles must not use a fixed arrangement")

        var random = Seeded(state: 42)
        let partial = AnimalRoster.assignments(existing: ["AnimalFox", nil, "AnimalFrog", "removed-asset", nil], using: &random)
        precondition(partial[0] == "AnimalFox" && partial[2] == "AnimalFrog")
        precondition(Set(partial).count == 5 && Set(partial).isSubset(of: Set(names)))
        let larger = AnimalRoster.assignments(existing: Array(repeating: nil, count: 32), using: &random)
        precondition(larger.count == 32 && Set(larger.prefix(15)).count == 15 && Set(larger.dropFirst(15).prefix(15)).count == 15)

        let piece = SavedPiece(solutionCells: [Cell(c: 0, r: 0)], solutionOrigin: Cell(c: 2, r: 3),
                               cells: [Cell(c: 0, r: 0)], gridOrigin: Cell(c: 2, r: 3), hinted: false,
                               hue: 0.4, brightness: 0.95, animalID: partial[0])
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        let data = try encoder.encode([piece])
        let restored = try decoder.decode([SavedPiece].self, from: data)
        precondition(restored[0].animalID == piece.animalID && restored[0].gridOrigin == piece.gridOrigin)

        var legacyJSON = try JSONSerialization.jsonObject(with: encoder.encode(piece)) as! [String: Any]
        legacyJSON.removeValue(forKey: "animalID")
        legacyJSON.removeValue(forKey: "locked")
        legacyJSON.removeValue(forKey: "initialTurns")
        var legacy = try decoder.decode(SavedPiece.self, from: JSONSerialization.data(withJSONObject: legacyJSON))
        precondition(legacy.animalID == nil && !legacy.locked && legacy.initialTurns == 0)
        legacy.animalID = AnimalRoster.assignments(existing: [legacy.animalID], using: &random)[0]
        let upgraded = try decoder.decode(SavedPiece.self, from: encoder.encode(legacy))
        precondition(upgraded.animalID == legacy.animalID)
        print("PASS: shuffled new puzzles, unique animals, stable resumes, partial/invalid assignments, legacy saves and persisted animal identity")
    }
}
