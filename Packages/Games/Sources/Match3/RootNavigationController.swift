//
//  RootNavigationController.swift
//  Match3
//
//  Created by nison chen on 2026/1/18.
//

import UIKit
import KTCore

final class RootNavigationController: UINavigationController, UIGestureRecognizerDelegate, UINavigationControllerDelegate {
    /// 目前（或剛離開）的那一局，用來在離開時把它的計時器停掉
    private weak var activeGame: GameViewController?

    override func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
        delegate = self
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === interactivePopGestureRecognizer {
            return !(topViewController is GameViewController)
        }
        return true
    }

    func navigationController(_ navigationController: UINavigationController,
                              didShow viewController: UIViewController,
                              animated: Bool) {
        let isGame = viewController is GameViewController
        interactivePopGestureRecognizer?.isEnabled = !isGame

        if let game = viewController as? GameViewController {
            activeGame = game
        } else {
            // 回到首頁了：上一局的倒數要停掉
            activeGame?.hostTearDown()
            activeGame = nil
        }
    }
}

// MARK: - 打發時間平台
extension RootNavigationController: GameHostControllable {
    func hostDidPause() {
        (topViewController as? GameViewController)?.hostPause()
    }

    func hostDidResume() {
        (topViewController as? GameViewController)?.hostResume()
    }

    func hostWillExit() {
        activeGame?.hostTearDown()
        (topViewController as? GameViewController)?.hostTearDown()
        activeGame = nil
        AudioManager.shared.stopBackgroundMusic()
    }
}
