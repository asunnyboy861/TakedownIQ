import StoreKit
import Combine

/// 用户当前有效的付费资格。
/// 唯一真源：UI 是否显示 Pro、"是否允许发起 AI 请求"、发给服务端的 JWS，全部读这一个对象，
/// 避免「界面认为你已付费、请求却拿到另一张凭证」这种分裂。
struct ProEntitlement: Equatable {
    enum Kind: String {
        case monthly, yearly, season, lifetime

        var displayName: String {
            switch self {
            case .monthly: return "Pro Monthly"
            case .yearly: return "Pro Annual"
            case .season: return "Season Pass"
            case .lifetime: return "Lifetime"
            }
        }
    }

    let productID: String
    let kind: Kind
    /// nil = 不限期（买断）；季票按 90 天窗口计算。
    let expiresAt: Date?
    let jws: String

    var isActive: Bool {
        guard let expiresAt else { return true }
        return expiresAt > .now
    }
}

@MainActor
final class PurchaseManager: ObservableObject {
    static let shared = PurchaseManager()

    static let monthlyID = "com.takedowniq.pro.monthly"
    static let yearlyID = "com.takedowniq.pro.yearly"
    static let seasonPassID = "com.takedowniq.season.pass"
    static let allIDs = [monthlyID, yearlyID, seasonPassID]

    /// 季票是非续订型订阅（NON_RENEWING_SUBSCRIPTION）：StoreKit 不提供到期日，
    /// 按购买时间 + 一个赛季窗口自行判定。必须与服务端 `plan.js` 的窗口保持一致。
    static let seasonWindowDays = 90

    @Published private(set) var activeEntitlement: ProEntitlement?
    @Published private(set) var isPro = false
    @Published var products: [Product] = []
    @Published var isLoading = false
    @Published var loadError: String?
    /// 恢复购买的结果提示（付费用户最需要看到"到底恢复到了什么"）。
    @Published var restoreMessage: String?

    private var transactionListener: Task<Void, Never>?
    private var lastRefresh: Date?
    /// UI 测试用：注入一条本地资格，验证"已付费用户永不再被要求付费"的界面路径。
    private let forcedEntitlement: ProEntitlement?

    private init() {
        var forced: ProEntitlement?
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTestPro") {
            forced = ProEntitlement(
                productID: Self.seasonPassID,
                kind: .season,
                expiresAt: Date.now.addingTimeInterval(TimeInterval(Self.seasonWindowDays) * 24 * 3600),
                jws: "ui-test-entitlement"
            )
        }
        #endif
        forcedEntitlement = forced
        if let forced {
            activeEntitlement = forced
            isPro = forced.isActive
        }
        transactionListener = listenForTransactions()
        Task { await loadProducts(); await refreshEntitlements() }
    }

    deinit { transactionListener?.cancel() }

    var yearlyProduct: Product? { products.first { $0.id == Self.yearlyID } }
    var monthlyProduct: Product? { products.first { $0.id == Self.monthlyID } }
    var seasonProduct: Product? { products.first { $0.id == Self.seasonPassID } }

    /// 发给 AI 服务端的凭证（与界面判定同源）。
    var entitlementJWS: String? { activeEntitlement?.jws }

    var entitlementSummary: String {
        guard let entitlement = activeEntitlement else { return "No active purchase" }
        if let expiresAt = entitlement.expiresAt {
            return "\(entitlement.kind.displayName) · active until \(expiresAt.formatted(date: .abbreviated, time: .omitted))"
        }
        return "\(entitlement.kind.displayName) · no expiry"
    }

    func loadProducts() async {
        isLoading = true
        do {
            products = try await Product.products(for: Self.allIDs)
                .sorted { $0.price < $1.price }
            loadError = products.isEmpty ? "Purchase options are loading. Check back soon." : nil
        } catch {
            loadError = "Unable to load purchase options. Check your connection and try again."
        }
        isLoading = false
    }

    func refreshIfStale(maxAge: TimeInterval = 60) async {
        if let lastRefresh, Date().timeIntervalSince(lastRefresh) < maxAge { return }
        await refreshEntitlements()
    }

    func purchase(_ product: Product) async -> Bool {
        // 季票是一次性非续订商品，StoreKit 允许重复购买 → 已生效时必须拦住，避免二次扣费。
        if product.id == Self.seasonPassID, isPro {
            loadError = "Your Season Pass is already active. No need to buy it again."
            return false
        }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    await refreshEntitlements()
                    loadError = nil
                    return isPro
                case .unverified:
                    loadError = "Apple could not verify this purchase. Try Restore Purchases."
                    return false
                }
            case .userCancelled:
                return false
            case .pending:
                loadError = "Purchase is pending approval. It will unlock automatically once approved."
                return false
            @unknown default:
                return false
            }
        } catch {
            loadError = "Purchase failed: \(error.localizedDescription)"
            return false
        }
    }

    func restorePurchases() async {
        isLoading = true
        restoreMessage = nil
        do {
            try await AppStore.sync()
        } catch {
            // sync 失败（例如无网络）不代表没买过，继续用本地交易记录刷新。
            loadError = "Couldn't reach the App Store: \(error.localizedDescription)"
        }
        await refreshEntitlements()
        isLoading = false
        restoreMessage = isPro
            ? "Restored — \(entitlementSummary)"
            : "No active purchase found on this Apple ID. If you bought it with another Apple ID, sign in with that one and try again."
    }

    /// 扫描当前交易，选出"最划算的一条有效资格"。
    func refreshEntitlements() async {
        if let forcedEntitlement {
            activeEntitlement = forcedEntitlement
            isPro = forcedEntitlement.isActive
            lastRefresh = Date()
            return
        }

        var best: ProEntitlement?

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  let candidate = entitlement(from: transaction, jws: result.jwsRepresentation) else { continue }
            best = better(best, candidate)
        }

        // 重装/换机后 currentEntitlements 偶发为空（尚未与 App Store 同步），
        // 用历史交易兜底，避免"已付费却要用户自己点恢复"。
        if best == nil {
            for await result in Transaction.all {
                guard case .verified(let transaction) = result,
                      let candidate = entitlement(from: transaction, jws: result.jwsRepresentation) else { continue }
                best = better(best, candidate)
            }
        }

        activeEntitlement = best
        isPro = best != nil
        lastRefresh = Date()
    }

    private func entitlement(from transaction: Transaction, jws: String) -> ProEntitlement? {
        guard !jws.isEmpty, transaction.revocationDate == nil else { return nil }
        let expiry = transaction.expirationDate

        switch transaction.productType {
        case .autoRenewable:
            guard let expiry, expiry > .now else { return nil }
            let kind: ProEntitlement.Kind = transaction.productID == Self.yearlyID ? .yearly : .monthly
            return ProEntitlement(productID: transaction.productID, kind: kind, expiresAt: expiry, jws: jws)
        case .nonRenewable:
            guard transaction.productID == Self.seasonPassID else { return nil }
            let seasonEnd = expiry ?? transaction.purchaseDate
                .addingTimeInterval(TimeInterval(Self.seasonWindowDays) * 24 * 3600)
            guard seasonEnd > .now else { return nil }
            return ProEntitlement(productID: transaction.productID, kind: .season, expiresAt: seasonEnd, jws: jws)
        case .nonConsumable:
            return ProEntitlement(productID: transaction.productID, kind: .lifetime, expiresAt: nil, jws: jws)
        default:
            return nil
        }
    }

    private func better(_ lhs: ProEntitlement?, _ rhs: ProEntitlement) -> ProEntitlement {
        guard let lhs else { return rhs }
        let lhsEnd = lhs.expiresAt ?? .distantFuture
        let rhsEnd = rhs.expiresAt ?? .distantFuture
        return rhsEnd > lhsEnd ? rhs : lhs
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task.detached { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    Task { @MainActor [weak self] in
                        await self?.refreshEntitlements()
                    }
                }
            }
        }
    }
}
