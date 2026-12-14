import Foundation

/// 殘局存檔（只有嵌入動物拼拼時會存）：每個模式各一份
struct GemSpinSavedGame: Codable {
    var level: Int
    var score: Int
    var remainingTime: Double
    var selectedRing: Int
    /// OrbColor.rawValue → 這一關已收集的數量
    var collected: [Int: Int]
    /// 每格一筆 [q, r, OrbColor.rawValue]
    var orbs: [[Int]]
    /// 動物版的出場順序（舊存檔沒有）
    var artworkOrder: [Int]?
    /// 剩下的「隨機」次數（舊存檔沒有，還原時給滿）
    var shufflesLeft: Int?
}

enum GemSpinSaveStore {
    /// slot：外層可以分開存（例如簡單／普通各一份）；空字串是原本那一份
    static func key(for mode: GemSpinMode, slot: String = "") -> String {
        let base = "GemSpin.embedded.savedGame.v2.\(mode.rawValue)"
        return slot.isEmpty ? base : "\(base).\(slot)"
    }

    static func load(key: String) -> GemSpinSavedGame? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(GemSpinSavedGame.self, from: data)
    }

    static func save(_ game: GemSpinSavedGame, key: String) {
        if let data = try? JSONEncoder().encode(game) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func clear(key: String) {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
