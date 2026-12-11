import AVFoundation
import UIKit

/// 遊戲音效（Sounds/ 資料夾裡的 sfx_*.wav）。nonisolated：背景執行緒載入時會用到
nonisolated enum SoundEffect: String, CaseIterable {
    case tap        // 按鈕
    case pick       // 拿起板塊
    case place      // 放到盤面
    case rotate     // 旋轉
    case drop       // 放不下、退回上方
    case hint       // 提示
    case clear      // 過關

    var fileName: String { "sfx_\(rawValue)" }
}

/// 音效與震動。設定可分別開關（存在 UserDefaults）。
/// 音效使用 ambient：會跟著靜音開關，也不會打斷其他 App 正在播的音樂。
final class Feedback {
    static let shared = Feedback()

    private static let soundKey = "SquarePuzzle.settings.sound"
    private static let hapticsKey = "SquarePuzzle.settings.haptics"

    var soundEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.soundKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.soundKey) }
    }

    var hapticsEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.hapticsKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.hapticsKey) }
    }

    /// 每種音效準備 3 個播放器，連續觸發時可以重疊播放
    private var players: [SoundEffect: [AVAudioPlayer]] = [:]
    private var nextPlayer: [SoundEffect: Int] = [:]
    private var isPrepared = false

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private let selection = UISelectionFeedbackGenerator()
    private let notification = UINotificationFeedbackGenerator()

    private init() {}

    /// 預先載入音效（App 啟動時呼叫一次，第一次播放才不會延遲）
    /// 在背景執行緒設定音訊並載入音效（在主執行緒做會卡畫面，系統也會一直警告）
    func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        Task.detached(priority: .userInitiated) {
            let loaded = Feedback.makePlayers()
            await MainActor.run { Feedback.shared.players = loaded }
        }
    }

    nonisolated private static func makePlayers() -> [SoundEffect: [AVAudioPlayer]] {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default)
        try? session.setActive(true)
        var result: [SoundEffect: [AVAudioPlayer]] = [:]
        for effect in SoundEffect.allCases {
            guard let url = Bundle.main.url(forResource: effect.fileName, withExtension: "wav")
                    ?? Bundle.main.url(forResource: effect.fileName, withExtension: "wav", subdirectory: "Sounds") else {
                #if DEBUG
                print("[SquarePuzzle] 找不到音效檔 \(effect.fileName).wav")
                #endif
                continue
            }
            result[effect] = (0..<3).compactMap { _ in
                let player = try? AVAudioPlayer(contentsOf: url)
                player?.prepareToPlay()
                return player
            }
        }
        return result
    }

    func play(_ effect: SoundEffect) {
        guard soundEnabled else { return }
        prepare()
        guard let list = players[effect], !list.isEmpty else { return }   // 還在背景載入時先略過
        let index = nextPlayer[effect, default: 0] % list.count
        nextPlayer[effect] = index + 1
        let player = list[index]
        player.currentTime = 0
        player.play()
    }

    // MARK: 遊戲動作（音效 + 震動）

    func tap() {
        play(.tap)
        if hapticsEnabled { selection.selectionChanged() }
    }

    func pick() {
        play(.pick)
        if hapticsEnabled { lightImpact.impactOccurred(intensity: 0.7) }
    }

    func place() {
        play(.place)
        if hapticsEnabled { mediumImpact.impactOccurred() }
    }

    func rotate() {
        play(.rotate)
        if hapticsEnabled { rigidImpact.impactOccurred(intensity: 0.6) }
    }

    func drop() {
        play(.drop)
        if hapticsEnabled { softImpact.impactOccurred(intensity: 0.8) }
    }

    /// 拖曳中預計落點改變時（只震動，不出聲）
    func snapChanged() {
        if hapticsEnabled { selection.selectionChanged() }
    }

    /// 不能做的動作（例如簡單模式點擊旋轉）
    func denied() {
        if hapticsEnabled { notification.notificationOccurred(.warning) }
    }

    func hint() {
        play(.hint)
        if hapticsEnabled { softImpact.impactOccurred() }
    }

    func clear() {
        play(.clear)
        if hapticsEnabled { notification.notificationOccurred(.success) }
    }

    /// 拿起板塊時呼叫，讓接下來的震動沒有延遲
    func prepareHaptics() {
        guard hapticsEnabled else { return }
        mediumImpact.prepare()
        selection.prepare()
    }
}
