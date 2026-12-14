//
//  HomeViewController.swift
//  Match3
//
//  Created by nison chen on 2026/1/6.
//
import UIKit

final class HomeViewController: UIViewController {
    private let engine: GameEngine

    // UI
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let hero = UIView()
    private let startButton = UIButton(type: .system)
    private let settingsButton = UIButton(type: .system)
    private let leaderboardButton = UIButton(type: .system)

    init(engine: GameEngine) {
        self.engine = engine
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Palette.background

        // Hero
        hero.backgroundColor = UIColor.black.withAlphaComponent(0.92)
        hero.layer.cornerRadius = 26
        hero.layer.shadowColor = UIColor.black.cgColor
        hero.layer.shadowOpacity = 0.15
        hero.layer.shadowRadius = 18
        hero.layer.shadowOffset = CGSize(width: 0, height: 10)

        // Title
        titleLabel.text = "Gem Pop"
        titleLabel.font = UIFont.systemFont(ofSize: 44, weight: .semibold)
        titleLabel.textColor = Palette.text
        titleLabel.textAlignment = .center

        subtitleLabel.text = "PUZZLE COLLECTION"
        subtitleLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        subtitleLabel.textColor = Palette.secondaryText
        subtitleLabel.textAlignment = .center
        subtitleLabel.tracking(3)

        // Buttons
        configPrimaryButton(startButton, title: "Start", image: "play.fill")
        configSecondaryButton(settingsButton, title: "Settings", image: "gearshape.fill")
        configSecondaryButton(leaderboardButton, title: "Leaderboard", image: "trophy.fill")

        startButton.addTarget(self, action: #selector(onStart), for: .touchUpInside)
        settingsButton.addTarget(self, action: #selector(onSettings), for: .touchUpInside)

        // Layout
        [hero, titleLabel, subtitleLabel, startButton, settingsButton, leaderboardButton].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }

        NSLayoutConstraint.activate([
            hero.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            hero.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 22),
            hero.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),
            hero.heightAnchor.constraint(equalToConstant: 260),

            titleLabel.topAnchor.constraint(equalTo: hero.bottomAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 22),
            titleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            subtitleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 22),
            subtitleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),

            startButton.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 26),
            startButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 22),
            startButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),
            startButton.heightAnchor.constraint(equalToConstant: 56),

            settingsButton.topAnchor.constraint(equalTo: startButton.bottomAnchor, constant: 14),
            settingsButton.leadingAnchor.constraint(equalTo: startButton.leadingAnchor),
            settingsButton.trailingAnchor.constraint(equalTo: startButton.trailingAnchor),
            settingsButton.heightAnchor.constraint(equalToConstant: 56),

            leaderboardButton.topAnchor.constraint(equalTo: settingsButton.bottomAnchor, constant: 14),
            leaderboardButton.leadingAnchor.constraint(equalTo: startButton.leadingAnchor),
            leaderboardButton.trailingAnchor.constraint(equalTo: startButton.trailingAnchor),
            leaderboardButton.heightAnchor.constraint(equalToConstant: 56),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        AudioManager.shared.playMenuMusic()
    }

    @objc private func onStart() {
        engine.startNewGame(level: 1)
        let vc = GameViewController(engine: engine)
        navigationController?.pushViewController(vc, animated: true)
    }

    @objc private func onSettings() {
        let vc = SettingsViewController()
        vc.modalPresentationStyle = .pageSheet
        present(vc, animated: true)
    }

    private func configPrimaryButton(_ btn: UIButton, title: String, image: String) {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.image = UIImage(systemName: image)
        config.imagePadding = 10
        config.cornerStyle = .capsule
        config.baseBackgroundColor = Palette.primary
        config.baseForegroundColor = Palette.text
        btn.configuration = config
        btn.layer.shadowColor = UIColor.black.cgColor
        btn.layer.shadowOpacity = 0.08
        btn.layer.shadowRadius = 12
        btn.layer.shadowOffset = CGSize(width: 0, height: 8)
    }

    private func configSecondaryButton(_ btn: UIButton, title: String, image: String) {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.image = UIImage(systemName: image)
        config.imagePadding = 10
        config.cornerStyle = .capsule
        config.baseBackgroundColor = .white
        config.baseForegroundColor = Palette.text
        btn.configuration = config
        btn.layer.borderWidth = 1
        btn.layer.borderColor = Palette.border.cgColor
        btn.layer.shadowColor = UIColor.black.cgColor
        btn.layer.shadowOpacity = 0.05
        btn.layer.shadowRadius = 10
        btn.layer.shadowOffset = CGSize(width: 0, height: 6)
    }
}

// MARK: - Small helper for tracking
private extension UILabel {
    func tracking(_ value: CGFloat) {
        guard let t = text else { return }
        let attr = NSMutableAttributedString(string: t)
        attr.addAttribute(.kern, value: value, range: NSRange(location: 0, length: attr.length))
        attributedText = attr
    }
}
