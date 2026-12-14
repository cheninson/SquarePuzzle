//
//  SettingsView.swift
//  Match3
//
//  Created by nison chen on 2026/1/6.
//

import UIKit

final class SettingsViewController: UIViewController {
    var onDismiss: (() -> Void)?
    private let musicSwitch = UISwitch()
    private let sfxSwitch = UISwitch()

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = Palette.interfaceStyle   // 原本固定淺色；典雅配色跟著 App
        view.backgroundColor = Palette.surface

        let title = UILabel()
        title.text = "Settings"
        title.font = UIFont.systemFont(ofSize: 36, weight: .bold)
        title.textColor = Palette.text

        let close = UIButton(type: .system)
        close.setImage(UIImage(systemName: "xmark"), for: .normal)
        close.tintColor = Palette.secondaryText
        close.backgroundColor = Palette.surface
        close.layer.cornerRadius = 22
        close.layer.shadowColor = UIColor.black.cgColor
        close.layer.shadowOpacity = 0.06
        close.layer.shadowRadius = 12
        close.layer.shadowOffset = CGSize(width: 0, height: 8)
        close.addTarget(self, action: #selector(onClose), for: .touchUpInside)

        let card = UIView()
        card.backgroundColor = Palette.surface
        card.layer.cornerRadius = 26
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = 0.08
        card.layer.shadowRadius = 18
        card.layer.shadowOffset = CGSize(width: 0, height: 12)

        musicSwitch.isOn = AudioManager.shared.isMusicEnabled
        sfxSwitch.isOn = AudioManager.shared.isSfxEnabled
        musicSwitch.addTarget(self, action: #selector(onMusicToggle(_:)), for: .valueChanged)
        sfxSwitch.addTarget(self, action: #selector(onSfxToggle(_:)), for: .valueChanged)

        let musicRow = makeToggleRow(title: "Music", toggle: musicSwitch, isOn: musicSwitch.isOn)
        let sfxRow = makeToggleRow(title: "Sound Effects", toggle: sfxSwitch, isOn: sfxSwitch.isOn)
        [musicRow, sfxRow].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }

        let backBtn = UIButton(type: .system)
        var cfg = UIButton.Configuration.filled()
        cfg.title = "Back"
        cfg.image = UIImage(systemName: "arrowshape.turn.up.backward")
        cfg.imagePadding = 10
        cfg.baseBackgroundColor = Palette.accentPink
        cfg.baseForegroundColor = Palette.onAccent
        cfg.cornerStyle = .large
        backBtn.configuration = cfg
        backBtn.addTarget(self, action: #selector(onClose), for: .touchUpInside)

        [title, close, card, backBtn].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview($0)
        }
        [musicRow, sfxRow].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview($0)
        }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 14),
            title.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 22),

            close.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            close.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: 44),

            card.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 18),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),

            musicRow.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            musicRow.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            musicRow.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),

            sfxRow.topAnchor.constraint(equalTo: musicRow.bottomAnchor, constant: 10),
            sfxRow.leadingAnchor.constraint(equalTo: musicRow.leadingAnchor),
            sfxRow.trailingAnchor.constraint(equalTo: musicRow.trailingAnchor),
            sfxRow.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),

            sfxRow.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -20),

            backBtn.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 18),
            backBtn.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 22),
            backBtn.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -22),
            backBtn.heightAnchor.constraint(equalToConstant: 56),
            backBtn.bottomAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -18),
        ])
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if (isBeingDismissed || presentingViewController == nil), let onDismiss {
            self.onDismiss = nil
            onDismiss()
        }
    }

    @objc private func onClose() { dismiss(animated: true) }

    @objc private func onMusicToggle(_ sender: UISwitch) {
        AudioManager.shared.setMusicEnabled(sender.isOn)
    }

    @objc private func onSfxToggle(_ sender: UISwitch) {
        AudioManager.shared.setSfxEnabled(sender.isOn)
    }

    private func makeToggleRow(title: String, toggle: UISwitch, isOn: Bool) -> UIView {
        let container = UIView()

        let label = UILabel()
        label.text = title
        label.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        label.textColor = Palette.text

        toggle.isOn = isOn
        toggle.onTintColor = Palette.accentPink

        [label, toggle].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview($0)
        }

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            label.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            label.topAnchor.constraint(greaterThanOrEqualTo: container.topAnchor),
            label.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor),

            toggle.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            toggle.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            toggle.leadingAnchor.constraint(greaterThanOrEqualTo: label.trailingAnchor, constant: 12),

            container.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])

        return container
    }
}
