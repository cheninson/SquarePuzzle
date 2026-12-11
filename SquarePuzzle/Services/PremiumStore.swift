import Combine
import Foundation
import StoreKit

/// 移除廣告（一次買斷、非消耗型內購，產品 ID 沿用舊的「完整版」）：
/// - 移除所有廣告（橫幅、提示／重整的獎勵廣告、過關插頁廣告）
/// - 所有關卡都免費，不需要購買就能玩到 10×10
///
/// App Store Connect 要建立一個「非消耗型」項目，產品 ID 要跟 `productID` 一樣。
@MainActor
final class PremiumStore: ObservableObject {
    static let shared = PremiumStore()

    static let productID = "com.cheninson.SquarePuzzle.fullversion"
    /// 購買狀態改變時發出（遊戲畫面收到就重畫：拿掉橫幅位置）
    static let didChangeNotification = Notification.Name("SquarePuzzle.premiumDidChange")
    private static let cacheKey = "SquarePuzzle.premium.unlocked"

    enum PurchaseOutcome {
        case purchased
        case pending
        case cancelled
        case failed(String)
    }

    /// 是否已購買。先用上次存的結果（離線也能馬上判斷），啟動後再跟 App Store 確認。
    @Published private(set) var isPremium: Bool
    @Published private(set) var product: Product?
    @Published private(set) var isBusy = false

    private var updatesTask: Task<Void, Never>?

    private init() {
        isPremium = UserDefaults.standard.bool(forKey: Self.cacheKey)
    }

    /// App 啟動時呼叫一次：監聽交易（例如家人共享、退款、在其他裝置購買）並確認目前權益
    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
        Task {
            await refreshEntitlements()
            await loadProduct()
        }
    }

    /// 商品的在地化價格，例如「NT$90」。還沒載入時是 nil。
    var displayPrice: String? { product?.displayPrice }

    func loadProduct() async {
        guard product == nil else { return }
        do {
            product = try await Product.products(for: [Self.productID]).first
            if product == nil { log("找不到商品 \(Self.productID)，請確認 App Store Connect 的設定") }
        } catch {
            log("商品載入失敗：\(error.localizedDescription)")
        }
    }

    /// 跟 App Store 確認目前是否擁有完整版（已退款的不算）
    func refreshEntitlements() async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        #if DEBUG
        if debugOverride { owned = true }
        #endif
        setPremium(owned)
    }

    func purchase() async -> PurchaseOutcome {
        guard !isBusy else { return .cancelled }
        isBusy = true
        defer { isBusy = false }
        await loadProduct()
        guard let product else {
            return .failed(L("目前無法連線到 App Store，請確認網路後再試一次。"))
        }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    return .failed(L("無法驗證這筆購買，請稍後再試一次。"))
                }
                await transaction.finish()
                setPremium(true)
                return .purchased
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// 恢復購買（換手機、重新安裝後使用）。回傳是否已擁有完整版。
    func restore() async -> Bool {
        guard !isBusy else { return isPremium }
        isBusy = true
        defer { isBusy = false }
        do { try await AppStore.sync() } catch { log("恢復購買失敗：\(error.localizedDescription)") }
        await refreshEntitlements()
        return isPremium
    }

    private func setPremium(_ value: Bool) {
        guard value != isPremium else { return }
        isPremium = value
        UserDefaults.standard.set(value, forKey: Self.cacheKey)
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    #if DEBUG
    private static let debugKey = "SquarePuzzle.premium.debugOverride"
    /// 開發用：不經過 App Store 直接模擬已購買
    var debugOverride: Bool {
        get { UserDefaults.standard.bool(forKey: Self.debugKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.debugKey)
            Task { await refreshEntitlements() }
        }
    }
    #endif

    private func log(_ message: String) {
        #if DEBUG
        print("[Store] \(message)")
        #endif
    }
}

/// 所有關卡都免費（最終關是 10×10）；購買只用來移除廣告。
enum PremiumAccess {
    static var isPremium: Bool { PremiumStore.shared.isPremium }

    /// 是否要顯示廣告
    static var showsAds: Bool { !isPremium }
}
