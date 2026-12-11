import SwiftUI
import UIKit
import KTCore
import Match3
import GemSpin

/// 動物拼拼以外的兩款遊戲：Match3、寶石旋轉（只開放單軌模式）。
/// 原始碼在 ../KillingTime/Packages/Games（跟「打發時間」共用同一個資料夾，改一邊兩邊都生效）。
/// 這裡負責：有殘局時問要不要繼續、全螢幕開啟、離開時收尾，以及把每局分數記進排行榜。
/// 殘局由遊戲自己存（離開、App 進背景時），這局結束（時間到）就清掉。
enum ArcadeGame {
    case match3
    case gemSpin

    /// 寶石旋轉目前只開放這個模式
    static let gemSpinMode: GemSpinMode = .singleRing

    var title: String {
        switch self {
        case .match3: return L("動物消消")
        case .gemSpin: return L("動物轉轉")
        }
    }

    var scoreBoard: ScoreBoard {
        switch self {
        case .match3: return .match3
        case .gemSpin: return .gemSpinSingle
        }
    }

    /// 簡單模式（跟動物拼拼的難度設定一樣）：不限時、不計入排行榜
    static var isEasy: Bool { GameSettings.savedMode == .easy }

    /// 殘局分開存：普通模式沿用原本那一份，簡單模式另外一份
    static var saveSlot: String { isEasy ? "easy" : "" }

    /// 目前難度有沒有殘局
    var savedGame: SavedGameSummary? {
        switch self {
        case .match3: return Match3Game.savedGame(saveSlot: Self.saveSlot)
        case .gemSpin: return GemSpinGame.savedGame(mode: Self.gemSpinMode, saveSlot: Self.saveSlot)
        }
    }

    /// 遊戲畫面（全螢幕）。resume：從殘局繼續；false 會清掉殘局開新局
    func makeViewController(resume: Bool, onClosed: @escaping () -> Void) -> UIViewController {
        let holder = ArcadeGames.Holder()
        let board = scoreBoard
        let onExit: @MainActor () -> Void = { ArcadeGames.close(holder, then: onClosed) }
        let easy = Self.isEasy
        let slot = Self.saveSlot
        // 簡單模式不限時、不會結束，本來就不會回報分數；保險起見也不記
        let onGameOver: @MainActor (Int) -> Void = { score in
            if !easy { _ = ScoreRankingStore.shared.record(board, score: score) }
        }
        let controller: UIViewController
        switch self {
        case .match3:
            // 圖示換成動物頭貼（跟動物拼拼同一組 15 隻），每關隨機挑 6 隻
            let animals = AnimalRoster.assetNames.compactMap { UIImage(named: $0) }
            controller = Match3Game.makeEmbeddedViewController(resume: resume, tileImages: animals,
                                                               elegantTheme: true,   // 典雅配色，淺色／深色跟著 App
                                                               homeButtonTitle: L("☰ 主畫面"),   // 左上角跟動物拼拼一樣
                                                               untimed: easy, saveSlot: slot,
                                                               searchLimit: easy ? nil : 3,   // 尋找：普通一局 3 次，簡單不限
                                                               helpPage: { onClose in HowToPlay.page(.pop, onClose: onClose) },
                                                               onExit: onExit, onGameOver: onGameOver)
        case .gemSpin:
            // 3 圈、每局從 15 隻裡隨機挑 10 種（整局固定）、兩隻相同的相鄰就消除；
            // 過關：第 1 關每種收集 2 隻，每關多 1 隻（上方分數卡顯示這 10 種的收集數）
            let animals = AnimalRoster.assetNames.compactMap { UIImage(named: $0) }
            controller = GemSpinGame.makeEmbeddedViewController(mode: Self.gemSpinMode, resume: resume,
                                                                tileImages: animals, matchCount: 2,
                                                                rings: 3, startCount: 10, levelsPerExtra: 10_000,
                                                                collectionBase: 2, collectionStep: 1,
                                                                elegantTheme: true,
                                                                homeButtonTitle: L("☰ 主畫面"),
                                                                displayTitle: L("動物轉轉"),
                                                                untimed: easy, saveSlot: slot,
                                                                helpPage: { onClose in HowToPlay.page(.spin, onClose: onClose) },
                                                                highScore: ScoreRankingStore.shared.best(board) ?? 0,
                                                                refillAvoidsMatches: true,   // 補上的動物不會跟旁邊一樣的連在一起
                                                                showsShuffle: true,                  // 棋盤下方的「隨機」按鈕
                                                                shuffleLimit: easy ? nil : 3,        // 隨機：普通一局 3 次，簡單不限（跟動物消消的尋找一樣）
                                                                onExit: onExit, onGameOver: onGameOver)
        }
        holder.controller = controller
        controller.modalPresentationStyle = .fullScreen
        controller.modalTransitionStyle = .crossDissolve   // 淡入淡出，跟動物拼拼進遊戲一樣
        return controller
    }
}

enum ArcadeGames {
    final class Holder { weak var controller: UIViewController? }

    #if DEBUG
    /// 寶石旋轉關卡測試（開發版）：設定畫面 → 開始 → 遊戲；離開遊戲回到設定畫面
    static func gemSpinTestScreen(onDismissed: @escaping () -> Void) -> UIViewController {
        final class Box { weak var host: UIViewController? }
        let box = Box()
        let view = GemSpinTestView(
            onStart: { rings, animals, match in
                guard let host = box.host else { return }
                let holder = Holder()
                let animalImages = AnimalRoster.assetNames.compactMap { UIImage(named: $0) }
                let game = GemSpinGame.makeEmbeddedViewController(
                    mode: ArcadeGame.gemSpinMode, resume: false,
                    tileImages: animalImages, matchCount: match,
                    rings: rings, startCount: animals, levelsPerExtra: 10_000,   // 動物數量固定
                    savesProgress: false,                                         // 不讀也不存殘局
                    collectionBase: 2, collectionStep: 1,                         // 過關條件跟正式版一樣
                    elegantTheme: true,
                    homeButtonTitle: L("☰ 主畫面"),
                    displayTitle: L("動物轉轉"),
                    refillAvoidsMatches: true,
                    showsShuffle: true, shuffleLimit: 3,                          // 跟普通模式一樣 3 次
                    onExit: { close(holder, then: {}) },                          // 回到設定畫面
                    onGameOver: { _ in }                                          // 不計分
                )
                holder.controller = game
                game.modalPresentationStyle = .fullScreen
                host.present(game, animated: true)
            },
            onDone: {
                box.host?.dismiss(animated: true, completion: onDismissed)
            }
        )
        let host = UIHostingController(rootView: view)
        host.modalPresentationStyle = .fullScreen
        host.view.backgroundColor = Theme.dynamic(Theme.backgroundPair)
        box.host = host
        return host
    }
    #endif

    /// 有殘局時的 alert：繼續遊戲／重新開始／取消。
    /// onChoice(true) 繼續、onChoice(false) 重新開始、onCancel 取消
    static func resumeAlert(for game: ArcadeGame, saved: SavedGameSummary,
                            onChoice: @escaping (_ resume: Bool) -> Void,
                            onCancel: @escaping () -> Void) -> UIAlertController {
        let message = L("%@ 上次玩到第 %lld 關，分數 %@。", game.title, saved.level, saved.score.formatted())
            + "\n" + L("重新開始會清除這次的進度，從第 1 關開始。")
        let alert = UIAlertController(title: L("繼續上次的遊戲？"), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("繼續遊戲"), style: .default) { _ in onChoice(true) })
        alert.addAction(UIAlertAction(title: L("重新開始"), style: .destructive) { _ in onChoice(false) })
        alert.addAction(UIAlertAction(title: L("取消"), style: .cancel) { _ in onCancel() })
        return alert
    }

    /// 離開：先讓遊戲存殘局、停掉音樂與計時器，再關掉整個遊戲畫面（連同它上面還開著的 alert 或結果頁）
    static func close(_ holder: Holder, then onClosed: @escaping () -> Void) {
        guard let controller = holder.controller else { return }
        holder.controller = nil   // 避免連按兩次
        (controller as? GameHostControllable)?.hostWillExit()
        // 等 alert 的按鈕動作跑完再關（寶石旋轉的「返回主畫面」是從 alert 按的）
        DispatchQueue.main.async {
            if let presenter = controller.presentingViewController {
                presenter.dismiss(animated: true, completion: onClosed)
            } else {
                onClosed()
            }
        }
    }
}
