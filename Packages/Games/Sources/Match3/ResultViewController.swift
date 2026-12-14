//
//  ResultViewController.swift
//  Match3
//
//  Created by nison chen on 2026/1/6.
//

import UIKit

final class ResultViewController: UIViewController {
    private let engine: GameEngine

    var onRestart: (() -> Void)?
    var onBackToHome: (() -> Void)?

    init(engine: GameEngine) {
        self.engine = engine
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = Palette.interfaceStyle   // 原本固定淺色；典雅配色跟著 App
        view.backgroundColor = Palette.surface

        let gameOver = UILabel()
        gameOver.text = "Game Over"
        gameOver.font = UIFont.systemFont(ofSize: 51, weight: .heavy)
        gameOver.textColor = Palette.text
        gameOver.textAlignment = .center

        let title = UILabel()
        title.text = "LEVEL \(engine.level)"
        title.font = UIFont.systemFont(ofSize: 20, weight: .semibold)
        title.textColor = Palette.text
        title.textAlignment = .center

        let target = UILabel()
        target.text = "TARGET x \(engine.targetCount)"
        target.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        target.textColor = Palette.text
        target.textAlignment = .center
        
        let iconsRow = UIStackView()
        iconsRow.axis = .horizontal
        iconsRow.spacing = 12
        iconsRow.alignment = .center
        iconsRow.distribution = .equalSpacing
        let kinds = TileKind.allCases
        for kind in kinds {
            let iv = UIImageView(image: engine.artwork(for: kind).map { kind.artworkBadge($0, size: 28, traits: traitCollection) }
                                 ?? UIImage(systemName: kind.systemImageName))
            iv.contentMode = .scaleAspectFit
            iv.tintColor = Palette.text
            iv.translatesAutoresizingMaskIntoConstraints = false
            iv.widthAnchor.constraint(equalToConstant: 28).isActive = true
            iv.heightAnchor.constraint(equalToConstant: 28).isActive = true
            iconsRow.addArrangedSubview(iv)
        }

        let score = UILabel()
        score.text = "\(engine.score)"
        score.font = UIFont.systemFont(ofSize: 56, weight: .heavy)
        score.textColor = Palette.accentPurple
        score.textAlignment = .center

        let best = UILabel()
        best.text = "HIGH SCORE: \(engine.bestScore)"
        best.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        best.textColor = Palette.secondaryText
        best.textAlignment = .center

        let restart = makePrimaryButton("Restart", system: "arrow.counterclockwise")
        restart.addTarget(self, action: #selector(onRestartTap), for: .touchUpInside)

        let back = makeSecondaryButton("Back to Home", system: "house.fill")
        back.addTarget(self, action: #selector(onBackTap), for: .touchUpInside)

        [gameOver, title, target, iconsRow, score, best, restart, back].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }

        NSLayoutConstraint.activate([
            gameOver.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 56),
            gameOver.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            title.topAnchor.constraint(equalTo: gameOver.bottomAnchor, constant: 80),
            title.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            target.topAnchor.constraint(equalTo: gameOver.bottomAnchor, constant: 120),
            target.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            iconsRow.topAnchor.constraint(equalTo: target.bottomAnchor, constant: 18),
            iconsRow.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            score.topAnchor.constraint(equalTo: iconsRow.bottomAnchor, constant: 18),
            score.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            score.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),

            best.topAnchor.constraint(equalTo: score.bottomAnchor, constant: 10),
            best.leadingAnchor.constraint(equalTo: score.leadingAnchor),
            best.trailingAnchor.constraint(equalTo: score.trailingAnchor),

            restart.bottomAnchor.constraint(equalTo: back.topAnchor, constant: -14),
            restart.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            restart.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            restart.heightAnchor.constraint(equalToConstant: 58),

            back.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -18),
            back.leadingAnchor.constraint(equalTo: restart.leadingAnchor),
            back.trailingAnchor.constraint(equalTo: restart.trailingAnchor),
            back.heightAnchor.constraint(equalToConstant: 58),
        ])
    }

    @objc private func onRestartTap() { onRestart?() }
    @objc private func onBackTap() { onBackToHome?() }

    private func makePrimaryButton(_ title: String, system: String) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.image = UIImage(systemName: system)
        config.imagePadding = 10
        config.cornerStyle = .large
        config.baseBackgroundColor = Palette.accentPurple
        config.baseForegroundColor = Palette.onAccent
        let btn = UIButton(configuration: config)
        btn.layer.shadowColor = UIColor.black.cgColor
        btn.layer.shadowOpacity = 0.08
        btn.layer.shadowRadius = 14
        btn.layer.shadowOffset = CGSize(width: 0, height: 10)
        return btn
    }

    private func makeSecondaryButton(_ title: String, system: String) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.image = UIImage(systemName: system)
        config.imagePadding = 10
        config.cornerStyle = .large
        config.baseBackgroundColor = Palette.surface
        config.baseForegroundColor = Palette.text
        let btn = UIButton(configuration: config)
        btn.layer.borderWidth = 1
        btn.layer.borderColor = Palette.border.cgColor
        btn.layer.shadowColor = UIColor.black.cgColor
        btn.layer.shadowOpacity = 0.05
        btn.layer.shadowRadius = 12
        btn.layer.shadowOffset = CGSize(width: 0, height: 8)
        return btn
    }
}
