import Foundation

@main
struct RandomPuzzlePickerTests {
    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
    }

    static func main() {
        let ids = (0..<8).map { "puzzle-\($0)" }
        var firstChoices = Set<String>()
        for seed in 1...100 {
            var random = Seeded(state: UInt64(seed))
            var picker = RandomPuzzlePicker()
            firstChoices.insert(picker.reconcile(availableIDs: ids, using: &random)!)
            var previous: String?
            for _ in 0..<10 {
                var cycle = Set<String>()
                for _ in ids.indices {
                    let id = picker.currentID!
                    precondition(ids.contains(id) && id != previous)
                    precondition(cycle.insert(id).inserted, "Exhaust the current cycle before repeating")
                    let before = random.state
                    precondition(picker.reconcile(availableIDs: ids.reversed(), using: &random) == id)
                    precondition(before == random.state, "Layout/sync must not reroll the recommendation")
                    previous = id
                    picker.advance(availableIDs: ids, using: &random)
                }
            }
            let remaining = ids.filter { $0 != picker.currentID }
            precondition(remaining.contains(picker.reconcile(availableIDs: remaining, using: &random)!))
            precondition(picker.reconcile(availableIDs: [], using: &random) == nil)
            precondition(picker.reconcile(availableIDs: ["only"], using: &random) == "only")
            precondition(picker.advance(availableIDs: ["only", "only"], using: &random) == "only")
        }
        precondition(firstChoices.count > 1, "Initial selection must be random")
        var tabs = [1: RandomPuzzlePicker(), 2: RandomPuzzlePicker()]
        let firstTab = tabs[1]!.reconcile(availableIDs: ["easy-a", "easy-b"])!
        tabs[2]!.reconcile(availableIDs: ["hard-a", "hard-b"])
        tabs[2]!.advance(availableIDs: ["hard-a", "hard-b"])
        precondition(tabs[1]!.currentID == firstTab, "Each difficulty retains its own browsing state")
        print("PASS: random choices, no immediate repeats, complete cycles, stable refresh, removed candidates, empty/single catalogs and independent tabs")
    }
}
