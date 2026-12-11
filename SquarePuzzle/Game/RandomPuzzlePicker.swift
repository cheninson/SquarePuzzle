import Foundation

/// Browsing never consumes or rewrites a puzzle's saved game.
struct RandomPuzzlePicker {
    private(set) var currentID: String?
    private var seen = Set<String>()

    @discardableResult
    mutating func reconcile(availableIDs: [String]) -> String? {
        var random = SystemRandomNumberGenerator()
        return reconcile(availableIDs: availableIDs, using: &random)
    }

    @discardableResult
    mutating func reconcile<R: RandomNumberGenerator>(availableIDs: [String], using random: inout R) -> String? {
        let available = Set(availableIDs)
        seen.formIntersection(available)
        if let currentID, available.contains(currentID) { return currentID }
        currentID = nil
        return advance(availableIDs: availableIDs, using: &random)
    }

    @discardableResult
    mutating func advance(availableIDs: [String]) -> String? {
        var random = SystemRandomNumberGenerator()
        return advance(availableIDs: availableIDs, using: &random)
    }

    /// Show every candidate once before starting another cycle; don't immediately repeat.
    @discardableResult
    mutating func advance<R: RandomNumberGenerator>(availableIDs: [String], using random: inout R) -> String? {
        let ids = Array(Set(availableIDs)).sorted()
        seen.formIntersection(ids)
        var candidates = ids.filter { !seen.contains($0) && $0 != currentID }
        if candidates.isEmpty {
            seen.removeAll(keepingCapacity: true)
            candidates = ids.filter { $0 != currentID }
        }
        currentID = candidates.randomElement(using: &random) ?? ids.first
        if let currentID { seen.insert(currentID) }
        return currentID
    }
}
