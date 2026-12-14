import Foundation

/// 殘局存檔（只有嵌入動物拼拼時會存）：盤面狀態 + 這一關剩下的秒數
struct Match3SavedGame: Codable {
    var engine: GameEngine.State
    var timeRemaining: Double
}

enum Match3SaveStore {
    /// 存檔位置：外層可以分開存（例如簡單／普通各一份）；空字串是原本那一份
    static var slot = ""
    private static var key: String { slot.isEmpty ? "Match3.embedded.savedGame.v1" : "Match3.embedded.savedGame.v1.\(slot)" }

    static func load() -> Match3SavedGame? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Match3SavedGame.self, from: data)
    }

    static func save(_ game: Match3SavedGame) {
        if let data = try? JSONEncoder().encode(game) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
