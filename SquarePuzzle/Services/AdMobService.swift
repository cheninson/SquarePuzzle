import Combine
import GoogleMobileAds
import UIKit
import UserMessagingPlatform

/// 所有廣告共用同意狀態與全螢幕鎖，防止插頁與獎勵廣告重疊。
@MainActor
final class AdMobService: NSObject, ObservableObject, RewardedAdService, FullScreenContentDelegate {
    static let shared = AdMobService()

    @Published private(set) var canRequestAds = false
    @Published private(set) var isGatheringConsent = false
    @Published private(set) var consentRevision = UUID()
    let cadence = InterstitialCadence()

    private var prepared = false
    private var sdkStarted = false
    private var interstitial: InterstitialAd?
    private var rewarded: RewardedAd?
    private var interstitialLoadedAt: Date?
    private var rewardedLoadedAt: Date?
    private var loadingInterstitial = false
    private var loadingRewarded = false
    private enum Presentation { case interstitial, rewarded }
    private var presentation: Presentation?
    private var interstitialCompletion: (() -> Void)?
    private var rewardSession: RewardedAdSession?

    var requiresPrivacyOptions: Bool {
        ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }

    /// 在 SwiftUI 根畫面出現後才收集同意，讓 UMP 有可用的 presenter。
    func prepare() async {
        // 已購買完整版：不顯示任何廣告，也不用收集廣告同意
        guard !prepared, PremiumAccess.showsAds else { return }
        prepared = true
        isGatheringConsent = true
        defer { isGatheringConsent = false }
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()) { error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume() }
                }
            }
            try await ConsentForm.loadAndPresentIfRequired(from: nil)
        } catch {
            log("隱私同意更新失敗：\(error.localizedDescription)")
        }
        // 更新失敗時也只依 UMP 判斷是否可沿用前次同意。
        await startAdsIfAllowed()
    }

    func showPrivacyOptions() async -> Bool {
        guard requiresPrivacyOptions, presentation == nil, !isGatheringConsent else { return false }
        isGatheringConsent = true
        defer { isGatheringConsent = false }
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from: nil)
            interstitial = nil
            rewarded = nil
            consentRevision = UUID()
            await startAdsIfAllowed()
            return true
        } catch {
            log("隱私選項顯示失敗：\(error.localizedDescription)")
            return false
        }
    }

    private func startAdsIfAllowed() async {
        canRequestAds = false
        guard ConsentInformation.shared.canRequestAds else {
            interstitial = nil
            rewarded = nil
            return
        }
        if !sdkStarted {
            sdkStarted = true
            await MobileAds.shared.start()
        }
        canRequestAds = true
        preload()
    }

    func preload() {
        guard PremiumAccess.showsAds, canRequestAds, ConsentInformation.shared.canRequestAds else { return }
        if !isFresh(interstitialLoadedAt) { interstitial = nil }
        if !isFresh(rewardedLoadedAt) { rewarded = nil }
        loadInterstitial()
        loadRewarded()
    }

    private func isFresh(_ date: Date?) -> Bool {
        guard let date else { return false }
        return Date().timeIntervalSince(date) < AdConfiguration.adLifetime
    }

    private func loadInterstitial() {
        guard interstitial == nil, !loadingInterstitial else { return }
        loadingInterstitial = true
        let revision = consentRevision
        Task {
            defer {
                loadingInterstitial = false
                if revision != consentRevision { preload() }
            }
            do {
                let ad = try await InterstitialAd.load(with: AdConfiguration.interstitialID, request: Request())
                guard canRequestAds, revision == consentRevision else { return }
                interstitial = ad
                interstitialLoadedAt = Date()
                ad.fullScreenContentDelegate = self
            } catch { log("插頁載入失敗：\(error.localizedDescription)") }
        }
    }

    private func loadRewarded() {
        guard rewarded == nil, !loadingRewarded else { return }
        loadingRewarded = true
        let revision = consentRevision
        Task {
            defer {
                loadingRewarded = false
                if revision != consentRevision { preload() }
            }
            do {
                let ad = try await RewardedAd.load(with: AdConfiguration.rewardedID, request: Request())
                guard canRequestAds, revision == consentRevision else { return }
                rewarded = ad
                rewardedLoadedAt = Date()
                ad.fullScreenContentDelegate = self
            } catch { log("獎勵廣告載入失敗：\(error.localizedDescription)") }
        }
    }

    /// 只能由過關選項的轉場呼叫。無廣告時直接繼續，待下次過關再試。
    func showInterstitialIfDue(completion: @escaping () -> Void) {
        guard PremiumAccess.showsAds, cadence.isDue, presentation == nil, !isGatheringConsent,
              canRequestAds, ConsentInformation.shared.canRequestAds,
              isFresh(interstitialLoadedAt), let ad = interstitial,
              let presenter = presenter() else {
            preload()
            completion()
            return
        }
        do { try ad.canPresent(from: presenter) }
        catch {
            interstitial = nil
            preload()
            completion()
            return
        }
        presentation = .interstitial
        interstitialCompletion = completion
        ad.present(from: presenter)
    }

    func showRewardedAd(completion: @escaping (RewardedAdResult) -> Void) {
        // 完整版不看廣告，直接給獎勵
        guard PremiumAccess.showsAds else {
            completion(.earned)
            return
        }
        guard presentation == nil, !isGatheringConsent,
              canRequestAds, ConsentInformation.shared.canRequestAds,
              isFresh(rewardedLoadedAt), let ad = rewarded,
              let presenter = presenter() else {
            preload()
            completion(.unavailable)
            return
        }
        do { try ad.canPresent(from: presenter) }
        catch {
            rewarded = nil
            preload()
            completion(.unavailable)
            return
        }
        presentation = .rewarded
        let session = RewardedAdSession(completion: completion)
        rewardSession = session
        ad.present(from: presenter) { [weak self] in
            // 關閉廣告本身不算成功；只接受 SDK 的獎勵事件。
            session.earnReward()
            self?.log("SDK 已確認取得獎勵")
        }
    }

    func adDidRecordImpression(_ ad: FullScreenPresentingAd) {
        if presentation == .interstitial { cadence.recordImpression() }
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        finishPresentation(failed: false)
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        log("全螢幕廣告播放失敗：\(error.localizedDescription)")
        finishPresentation(failed: true)
    }

    private func finishPresentation(failed: Bool) {
        let interstitialDone = interstitialCompletion
        let session = rewardSession
        if presentation == .interstitial { interstitial = nil }
        if presentation == .rewarded { rewarded = nil }
        presentation = nil
        interstitialCompletion = nil
        rewardSession = nil
        preload()
        // SDK 關閉回呼後回到下一個 run loop，再換關或顯示訊息。
        DispatchQueue.main.async {
            interstitialDone?()
            session?.finish(failed: failed)
        }
    }

    private func presenter() -> UIViewController? {
        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              var controller = windowScene.windows.first(where: \.isKeyWindow)?.rootViewController else { return nil }
        while let presented = controller.presentedViewController { controller = presented }
        guard !controller.isBeingDismissed, !(controller is UIAlertController) else { return nil }
        return controller
    }

    private func log(_ message: String) {
        #if DEBUG
        print("[AdMob] \(message)")
        #endif
    }
}
