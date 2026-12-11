import Foundation

@main
struct PlayerProfileTests {
    static func main() {
        let suite = "AnimalPlayground.PlayerProfileTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        // 升級不能沿用使用者輸入，也不能清掉成績與購買權益。
        defaults.set("舊的自訂名稱", forKey: "SquarePuzzle.nickname")
        defaults.set("player1234", forKey: "SquarePuzzle.defaultNickname")
        defaults.set(Data([1, 2, 3]), forKey: "SquarePuzzle.personalBests.v2")
        defaults.set(true, forKey: "SquarePuzzle.premium.unlocked")
        let before = PlayerProfile.nickname(for: "existing-player")
        PlayerProfile.removeLegacyNickname(from: defaults)
        PlayerProfile.removeLegacyNickname(from: defaults)
        precondition(defaults.object(forKey: "SquarePuzzle.nickname") == nil)
        precondition(defaults.object(forKey: "SquarePuzzle.defaultNickname") == nil)
        precondition(defaults.data(forKey: "SquarePuzzle.personalBests.v2") == Data([1, 2, 3]))
        precondition(defaults.bool(forKey: "SquarePuzzle.premium.unlocked"))
        precondition(PlayerProfile.nickname(for: "existing-player") == before)

        // 各次讀取、不同 locale 及 UTF-8 識別碼仍得到固定、安全的名稱。
        let ids = (0..<1000).map { "player-id-\($0)" } + ["中文玩家", "👾", "<script>custom name</script>"]
        let names = ids.map { PlayerProfile.nickname(for: $0) }
        precondition(Set(names).count == ids.count)
        for (id, name) in zip(ids, names) {
            precondition(name == PlayerProfile.nickname(for: id))
            precondition(name.count == 16)
            precondition(name.range(of: "^player[0-9a-f]{10}$", options: .regularExpression) != nil)
            precondition(!name.contains(id))
        }
        defaults.set("another custom name", forKey: "SquarePuzzle.nickname")
        precondition(PlayerProfile.nickname(for: "existing-player") == before)
        print("PASS: stable system names, safe output, legacy nickname removal, preserved scores and purchase entitlement")
    }
}
