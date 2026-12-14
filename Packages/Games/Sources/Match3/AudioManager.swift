import AVFoundation

final class AudioManager {
    static let shared = AudioManager()

    private enum Keys {
        static let musicEnabled = "Match3Audio.musicEnabled"
        static let sfxEnabled = "Match3Audio.sfxEnabled"
    }

    private let bundle = Bundle.module   // 音效放在這個模組自己的資源裡
    private let fileExtension = "mp3"
    private var backgroundPlayer: AVAudioPlayer?
    private var currentBackgroundName: String?

    private(set) var isMusicEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isMusicEnabled, forKey: Keys.musicEnabled)
            if isMusicEnabled {
                resumeBackgroundIfNeeded()
            } else {
                backgroundPlayer?.stop()
            }
        }
    }

    private(set) var isSfxEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isSfxEnabled, forKey: Keys.sfxEnabled)
        }
    }

    private init() {
        let defaults = UserDefaults.standard
        let musicDefault = defaults.object(forKey: Keys.musicEnabled) as? Bool ?? true
        let sfxDefault = defaults.object(forKey: Keys.sfxEnabled) as? Bool ?? true
        self.isMusicEnabled = musicDefault
        self.isSfxEnabled = sfxDefault
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    func setMusicEnabled(_ enabled: Bool) {
        guard enabled != isMusicEnabled else { return }
        isMusicEnabled = enabled
    }

    func setSfxEnabled(_ enabled: Bool) {
        guard enabled != isSfxEnabled else { return }
        isSfxEnabled = enabled
    }

    func playMenuMusic() {
        playBackground(named: "menu")
    }

    func playGameMusic() {
        playBackground(named: "gbm")
    }

    func stopBackgroundMusic() {
        backgroundPlayer?.stop()
    }

    private func playBackground(named name: String) {
        currentBackgroundName = name
        guard isMusicEnabled else { return }

        if let player = backgroundPlayer, player.url == url(for: name) {
            if !player.isPlaying {
                player.play()
            }
            return
        }

        guard let url = url(for: name) else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.numberOfLoops = -1
            player.prepareToPlay()
            backgroundPlayer = player
            player.play()
        } catch {
            backgroundPlayer = nil
        }
    }

    private func resumeBackgroundIfNeeded() {
        guard let name = currentBackgroundName else { return }
        playBackground(named: name)
    }

    private func url(for name: String) -> URL? {
        if let cached = backgroundPlayer, cached.url?.lastPathComponent == "\(name).\(fileExtension)" {
            return cached.url
        }
        return [
            bundle.url(forResource: name, withExtension: fileExtension),
            bundle.url(forResource: name, withExtension: fileExtension, subdirectory: "sounds"),
            bundle.url(forResource: "sounds/\(name)", withExtension: fileExtension)
        ].compactMap { $0 }.first
    }
}
