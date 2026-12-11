import Foundation

/// Stable identifiers also let old boards retain their characters when the catalog grows.
enum AnimalRoster {
    static let assetNames = [
        "AnimalCat", "AnimalDog", "AnimalRabbit", "AnimalPanda", "AnimalFox",
        "AnimalBear", "AnimalLion", "AnimalKoala", "AnimalPenguin", "AnimalPig",
        "AnimalFrog", "AnimalElephant", "AnimalMonkey", "AnimalChick", "AnimalDeer",
    ]

    static func assignments(existing: [String?]) -> [String] {
        var generator = SystemRandomNumberGenerator()
        return assignments(existing: existing, using: &generator)
    }

    /// Fill unassigned/legacy pieces without changing any valid saved assignment.
    /// Up to fifteen pieces receive different animals; larger future boards use shuffled batches.
    static func assignments<R: RandomNumberGenerator>(existing: [String?], using generator: inout R) -> [String] {
        let valid = Set(assetNames)
        let preserved = existing.map { value -> String? in
            guard let value, valid.contains(value) else { return nil }
            return value
        }
        if preserved.allSatisfy({ $0 != nil }) { return preserved.compactMap { $0 } }
        let reserved = Set(preserved.compactMap { $0 })
        var available = assetNames.filter { !reserved.contains($0) }.shuffled(using: &generator)
        return preserved.map { value in
            if let value { return value }
            if available.isEmpty { available = assetNames.shuffled(using: &generator) }
            return available.removeLast()
        }
    }
}
