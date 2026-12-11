import CryptoKit
import Foundation

/// 排行榜名稱只由系統產生；不讀取玩家輸入或舊雲端紀錄中的暱稱。
enum PlayerProfile {
    /// 同一個玩家在不同裝置、各遊戲的名稱相同，長度維持在既有的 16 字限制內。
    static func nickname(for playerID: String) -> String {
        let digest = SHA256.hash(data: Data(("AnimalPlayground.player.v1:" + playerID).utf8))
        return "player" + digest.prefix(5).map { String(format: "%02x", $0) }.joined()
    }

    /// 升級時移除本機舊暱稱，不再提供修改或顯示自己的名稱。
    static func removeLegacyNickname(from defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: "SquarePuzzle.nickname")
        defaults.removeObject(forKey: "SquarePuzzle.defaultNickname")
    }
}
