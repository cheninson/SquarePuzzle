import AVFoundation

final class SoundEffectPlayer {
    private var players: [String: AVAudioPlayer] = [:]
    private var urlCache: [String: URL] = [:]
    private let fileExtension = "mp3"
    private let audioQueue = DispatchQueue(label: "com.match3.sound-effects", qos: .userInitiated)
    private let preloadNames = (1...8).map { "clear-combo-\($0)" } + ["gameover", "special", "success"]

    init() {
        preload()
    }

    func playCombo(level: Int) {
        let clamped = min(max(level, 1), 8)
        play(named: "clear-combo-\(clamped)")
    }

    func playGameOver() {
        play(named: "gameover")
    }

    func playSpecial() {
        play(named: "special")
    }

    func playSuccess() {
        play(named: "success")
    }

    private func play(named name: String) {
        guard AudioManager.shared.isSfxEnabled else { return }
        var readyPlayer: AVAudioPlayer?
        audioQueue.sync { [weak self] in
            guard let self else { return }
            readyPlayer = self.player(for: name)
        }
        guard let player = readyPlayer else { return }
        if player.isPlaying {
            player.currentTime = 0
        }
        player.play()
    }

    private func preload() {
        audioQueue.async { [weak self] in
            guard let self else { return }
            for name in self.preloadNames {
                _ = self.player(for: name)
            }
        }
    }

    private func player(for name: String) -> AVAudioPlayer? {
        if let cached = players[name] {
            return cached
        }

        guard let url = resolveURL(for: name) else { return nil }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            players[name] = player
            return player
        } catch {
            return nil
        }
    }

    private func resolveURL(for name: String) -> URL? {
        if let cached = urlCache[name] { return cached }
        let url = [
            Bundle.module.url(forResource: name, withExtension: fileExtension),
            Bundle.module.url(forResource: name, withExtension: fileExtension, subdirectory: "sounds"),
            Bundle.module.url(forResource: "sounds/\(name)", withExtension: fileExtension)
        ].compactMap { $0 }.first
        if let url {
            urlCache[name] = url
        }
        return url
    }
}
