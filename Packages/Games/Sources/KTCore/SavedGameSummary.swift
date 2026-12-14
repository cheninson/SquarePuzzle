/// 嵌入其他 App 時，遊戲有存下來的殘局：外層 App 用這些資訊問玩家要不要繼續
public struct SavedGameSummary: Sendable, Equatable {
    /// 玩到第幾關
    public let level: Int
    /// 目前分數
    public let score: Int

    public init(level: Int, score: Int) {
        self.level = level
        self.score = score
    }
}
