import GoogleMobileAds
import SwiftUI

/// 固定 320×50 的橫幅，外層靠底置中，所有 SpriteKit 頁面共用同一個實例。
struct AdBannerView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> BannerController { BannerController() }
    func updateUIViewController(_ uiViewController: BannerController, context: Context) {}

    final class BannerController: UIViewController, BannerViewDelegate {
        private let banner = BannerView(adSize: AdSizeBanner)
        private var didLoad = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            banner.adUnitID = AdConfiguration.bannerID
            banner.rootViewController = self
            banner.delegate = self
            banner.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(banner)
            NSLayoutConstraint.activate([
                banner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                banner.centerYAnchor.constraint(equalTo: view.centerYAnchor),
                banner.widthAnchor.constraint(equalToConstant: 320),
                banner.heightAnchor.constraint(equalToConstant: AdConfiguration.bannerHeight),
            ])
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard !didLoad else { return }
            load()
        }

        private func load() {
            guard AdMobService.shared.canRequestAds, view.window != nil else { return }
            didLoad = true
            banner.load(Request())
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            #if DEBUG
            print("[AdMob] 橫幅載入失敗：\(error.localizedDescription)")
            #endif
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.load() }
        }
    }
}
