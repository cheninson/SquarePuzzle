import UIKit

/// UIKit 遊戲的根 view controller 可以選擇實作這個協定，讓平台通知它：
/// - 玩家按了「返回目錄」按鈕、正在詢問要不要離開 → 暫停
/// - 玩家選「繼續玩」→ 恢復
/// - 玩家確定離開 → 收尾（停音樂、停計時器）
/// 三個方法都有預設的空實作，用得到的再寫就好。
@MainActor
public protocol GameHostControllable: AnyObject {
    func hostDidPause()
    func hostDidResume()
    func hostWillExit()
}

public extension GameHostControllable {
    func hostDidPause() {}
    func hostDidResume() {}
    func hostWillExit() {}
}
