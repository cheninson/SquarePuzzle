import SwiftUI
import SpriteKit

/// 全螢幕顯示遊戲場景。GameScene 會自己用 safeAreaInsets 避開瀏海與 Home 指示條。
struct ContentView: View {
    @ObservedObject private var ads = AdMobService.shared
    /// 購買完整版後拿掉橫幅（連同底部保留的空間）
    @ObservedObject private var store = PremiumStore.shared
    @Environment(\.scenePhase) private var scenePhase
    /// 實際外觀（跟隨系統或設定），變了就通知遊戲畫面重畫
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(AppearanceSetting.storageKey) private var appearance = AppearanceSetting.system.rawValue
    @State private var scene: GameScene = {
        let scene = GameScene(size: CGSize(width: 390, height: 844))
        scene.scaleMode = .resizeFill
        return scene
    }()

    var body: some View {
        ZStack(alignment: .bottom) {
            SpriteView(scene: scene, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()
                .allowsHitTesting(!ads.isGatheringConsent)

            if !store.isPremium {
                Group {
                    if ads.canRequestAds {
                        AdBannerView().id(ads.consentRevision)
                    } else {
                        Color.clear
                    }
                }
                .frame(height: AdConfiguration.bannerHeight)
                .frame(maxWidth: .infinity)
                .padding(.top, AdConfiguration.bannerSpacing)
                .background(Theme.color(Theme.backgroundPair))
            }
        }
        .background(Theme.color(Theme.backgroundPair))
        .onAppear {
            AppearanceSetting.applyToWindows()
            scene.appearanceDidChange(isDark: colorScheme == .dark)
        }
        .onChange(of: appearance) { _, _ in AppearanceSetting.applyToWindows() }
        .onChange(of: colorScheme) { _, scheme in scene.appearanceDidChange(isDark: scheme == .dark) }
        .task { await ads.prepare() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { ads.preload() }
        }
    }
}

#Preview {
    ContentView()
}
