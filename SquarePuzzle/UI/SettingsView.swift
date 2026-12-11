import SwiftUI
import UIKit

/// 設定頁（整頁的 view controller，不是彈出視窗）
struct SettingsView: View {
    /// 開發版診斷文字（由遊戲畫面帶進來）
    let diagnostics: [String]
    let onDone: () -> Void

    @ObservedObject private var ads = AdMobService.shared
    @ObservedObject private var store = PremiumStore.shared
    /// 購買／恢復購買的結果訊息
    @State private var storeMessage: String?
    @State private var mode: GameMode? = GameSettings.savedMode
    @State private var sound = Feedback.shared.soundEnabled
    @State private var haptics = Feedback.shared.hapticsEnabled
    @AppStorage(AppearanceSetting.storageKey) private var appearance = AppearanceSetting.system.rawValue
    @State private var privacyFailed = false

    private let mint = Theme.color(Theme.accentPair)

    var body: some View {
        NavigationStack {
            Form {
                // 免廣告：購買按鈕在主畫面與遊戲畫面右上角；這裡只顯示狀態、恢復購買
                Section {
                    if store.isPremium {
                        Label(L("已移除廣告"), systemImage: "checkmark.seal.fill")
                            .foregroundStyle(mint)
                    }
                    Button(L("恢復購買")) {
                        Task {
                            storeMessage = await store.restore()
                                ? L("已恢復購買，不會再有廣告。")
                                : L("這個 Apple 帳號沒有找到移除廣告的購買紀錄。")
                        }
                    }
                    .disabled(store.isBusy)
                    if let storeMessage {
                        Text(storeMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                    #if DEBUG
                    Toggle("模擬已購買（開發版）", isOn: Binding(
                        get: { store.debugOverride },
                        set: { store.debugOverride = $0 }))
                    #endif
                } header: {
                    Text(L("免廣告"))
                } footer: {
                    Text(L("想購買免廣告，請按主畫面或遊戲畫面右上角的「✨ 免廣告」。換手機或重新安裝後，可以在這裡恢復購買。"))
                }
                .task { await store.loadProduct() }

                // 難度
                Section {
                    ForEach(GameMode.allCases, id: \.self) { option in
                        Button {
                            mode = option
                            GameSettings.savedMode = option
                        } label: {
                            HStack {
                                // 簡單後面接一行小字「不列入排行榜」；普通沒有說明
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(option.title).foregroundStyle(.primary)
                                    if !option.detail.isEmpty {
                                        Text(option.detail).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if mode == option {
                                    Image(systemName: "checkmark").foregroundStyle(mint)
                                }
                            }
                        }
                    }
                } header: {
                    Text(L("難度"))
                }

                // 外觀：跟隨系統（預設）、淺色、深色
                Section {
                    Picker(L("外觀"), selection: $appearance) {
                        ForEach(AppearanceSetting.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: appearance) { _, _ in AppearanceSetting.applyToWindows() }
                } header: {
                    Text(L("外觀"))
                } footer: {
                    Text(L("預設跟隨手機的淺色／深色設定。"))
                }

                // 音效、震動
                Section {
                    Toggle(L("音效"), isOn: $sound)
                        .onChange(of: sound) { _, on in
                            Feedback.shared.soundEnabled = on
                            if on { Feedback.shared.play(.tap) }
                        }
                    Toggle(L("震動"), isOn: $haptics)
                        .onChange(of: haptics) { _, on in
                            Feedback.shared.hapticsEnabled = on
                            if on { Feedback.shared.place() }
                        }
                } header: {
                    Text(L("音效與震動"))
                }

                // 隱私（新手教學改成每個遊戲右上角的「？」）
                Section {
                    if ads.requiresPrivacyOptions && !store.isPremium {
                        Button(L("廣告隱私選項")) {
                            Task { privacyFailed = !(await ads.showPrivacyOptions()) }
                        }
                        if privacyFailed {
                            Text(L("目前無法開啟隱私選項，請稍後再試。")).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }

                #if DEBUG
                Section("開發診斷（只有開發版看得到）") {
                    ForEach(Array(diagnostics.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption.monospaced()).textSelection(.enabled)
                    }
                }
                #endif
            }
            .navigationTitle(L("設定"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L("完成"), action: onDone).bold()
                }
            }
        }
        .tint(mint)
    }

}

/// 把 SwiftUI 畫面包成整頁的 view controller
enum HostedScreen {
    private final class Holder { weak var controller: UIViewController? }

    static func make<Content: View>(_ build: (@escaping () -> Void) -> Content,
                                    onDismissed: @escaping () -> Void) -> UIViewController {
        let holder = Holder()
        let content = build {
            holder.controller?.dismiss(animated: true) { onDismissed() }
        }
        let host = UIHostingController(rootView: content)
        host.modalPresentationStyle = .fullScreen
        host.modalTransitionStyle = .crossDissolve   // 淡入淡出，跟遊戲畫面切換一樣
        host.view.backgroundColor = Theme.dynamic(Theme.backgroundPair)
        holder.controller = host
        return host
    }

    static func settings(diagnostics: [String], onDismissed: @escaping () -> Void) -> UIViewController {
        make({ done in SettingsView(diagnostics: diagnostics, onDone: done) }, onDismissed: onDismissed)
    }

    static func leaderboard(onDismissed: @escaping () -> Void) -> UIViewController {
        make({ done in LeaderboardView(onDone: done) }, onDismissed: onDismissed)
    }
}
