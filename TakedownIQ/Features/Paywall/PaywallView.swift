import SwiftUI
import StoreKit

struct PaywallView: View {
    @StateObject private var purchaseManager = PurchaseManager.shared
    @Environment(\.dismiss) private var dismiss
    @State private var purchasing = false
    @State private var showManage = false
    @State private var selectedID: String?
    @State private var yearlyTrialEligible = false

    private var selectedProduct: Product? {
        if let selectedID, let match = purchaseManager.products.first(where: { $0.id == selectedID }) {
            return match
        }
        return purchaseManager.seasonProduct ?? purchaseManager.yearlyProduct ?? purchaseManager.monthlyProduct
    }

    private var selectedIsTrial: Bool {
        selectedProduct?.id == PurchaseManager.yearlyID && yearlyTrialEligible
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.matBG.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 20) {
                        header
                        if purchaseManager.isPro {
                            proActiveCard
                        } else {
                            valueGrid
                            priceTable
                            legalLinks
                            disclosure
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Unlock the Season")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(isPresented: $showManage) { manageSheet }
            .task(id: purchaseManager.products.count) {
                await checkTrialEligibility()
            }
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Image(systemName: "bolt.shield.fill")
                .font(.system(size: 44))
                .foregroundStyle(Color.volt)
            Text("Unlimited film study")
                .font(.largeTitle.weight(.heavy))
            Text("Grade every match this season. No auto-renewal on the Season Pass.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var valueGrid: some View {
        VStack(spacing: 12) {
            valueRow(icon: "film.stack.fill", title: "Unlimited AI breakdowns", detail: "Timestamps, thumbnails and a fix for every moment")
            valueRow(icon: "scalemass.fill", title: "Full Safe Cut engine", detail: "Target class, safe curve and parent weekly report")
            valueRow(icon: "bubble.left.and.bubble.right.fill", title: "Unlimited Coach TD chat", detail: "Ask about any position, any time")
            valueRow(icon: "lock.shield.fill", title: "No account, no ads", detail: "Your film stays yours — frames are extracted on device")
        }
    }

    private func valueRow(icon: String, title: String, detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.volt)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .matCard()
    }

    /// 已购用户打开付费墙时必须看到"你已经是 Pro"，而不是一排价格按钮（旧版会让人以为没买成功）。
    private var proActiveCard: some View {
        VStack(spacing: 14) {
            Label("Pro is active on this Apple ID", systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(Color.matSuccess)
            Text(purchaseManager.entitlementSummary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                dismiss()
            } label: {
                Text("BACK TO FILMING")
            }
            .buttonStyle(VoltButtonStyle())
            Button("Restore Purchases") {
                Task { await purchaseManager.restorePurchases() }
            }
            .font(.subheadline)
            .foregroundStyle(Color.volt)
            Button("Manage Purchase") { showManage = true }
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let message = purchaseManager.restoreMessage {
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            legalLinks
        }
        .frame(maxWidth: .infinity)
        .matCard()
    }

    private var priceTable: some View {
        VStack(spacing: 12) {
            if purchaseManager.products.isEmpty {
                ProgressView()
                    .tint(.volt)
                    .frame(maxWidth: .infinity, minHeight: 120)
                Text(purchaseManager.loadError ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                if let season = purchaseManager.seasonProduct {
                    priceCard(
                        product: season,
                        badge: "ONE 90-DAY SEASON · NO AUTO-RENEWAL",
                        footnote: "Best fit for a Nov–Feb season",
                        highlight: true
                    )
                }
                if let yearly = purchaseManager.yearlyProduct {
                    priceCard(
                        product: yearly,
                        badge: yearlyTrialEligible ? "7-DAY FREE TRIAL · $49.99/YEAR AFTER" : "BEST VALUE PER MONTH",
                        footnote: "Renews yearly unless canceled",
                        highlight: false
                    )
                }
                if let monthly = purchaseManager.monthlyProduct {
                    priceCard(
                        product: monthly,
                        badge: "MONTH TO MONTH",
                        footnote: "Shortest commitment",
                        highlight: false
                    )
                }
            }

            Button {
                Task { await buySelected() }
            } label: {
                if purchasing {
                    ProgressView().tint(.black)
                } else {
                    Text(selectedIsTrial ? "START FREE TRIAL" : "CONTINUE · \(selectedProduct?.displayPrice ?? "")")
                }
            }
            .buttonStyle(VoltButtonStyle())
            .disabled(purchasing || purchaseManager.products.isEmpty)

            Button("Restore Purchases") {
                Task { await purchaseManager.restorePurchases() }
            }
            .font(.subheadline)
            .foregroundStyle(Color.volt)

            if let message = purchaseManager.restoreMessage {
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if let error = purchaseManager.loadError {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(Color.matChance)
                    .multilineTextAlignment(.center)
            }

            Button("Manage Subscription") { showManage = true }
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func priceCard(product: Product, badge: String, footnote: String, highlight: Bool) -> some View {
        let selected = selectedProduct?.id == product.id
        return Button {
            selectedID = product.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(product.displayName).font(.headline)
                    Text(badge).font(.caption2.bold()).foregroundStyle(highlight ? Color.volt : .secondary)
                    Text(footnote).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(product.displayPrice).font(.title3.weight(.heavy))
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Color.volt : .secondary)
                }
            }
            .padding(16)
            .background(highlight ? Color.volt.opacity(0.12) : Color.matSurface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(selected ? Color.volt : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel("\(product.displayName), \(product.displayPrice)")
    }

    private var legalLinks: some View {
        HStack(spacing: 16) {
            Link("Privacy Policy", destination: AppState.policyBaseURL.appending(path: "privacy.html"))
            Link("Terms of Use", destination: AppState.policyBaseURL.appending(path: "terms.html"))
            Link("Support", destination: AppState.policyBaseURL.appending(path: "support.html"))
        }
        .font(.caption2)
        .tint(.volt)
    }

    private var disclosure: some View {
        Text("Payment is charged to your Apple ID account at confirmation of purchase. Auto-renewable plans renew unless canceled at least 24 hours before the end of the current period. Any unused portion of a free trial is forfeited when a subscription is purchased. The Season Pass is a one-time 90-day purchase and does not renew. Manage or cancel anytime in Settings.")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    private var manageSheet: some View {
        ManageSubscriptionsSheet()
    }

    private func checkTrialEligibility() async {
        guard let yearly = purchaseManager.yearlyProduct,
              let subscription = yearly.subscription else {
            yearlyTrialEligible = false
            return
        }
        let eligible = await Product.SubscriptionInfo.isEligibleForIntroOffer(for: subscription.subscriptionGroupID)
        await MainActor.run { yearlyTrialEligible = eligible && subscription.introductoryOffer != nil }
    }

    private func buySelected() async {
        guard let product = selectedProduct else { return }
        purchasing = true
        let success = await purchaseManager.purchase(product)
        purchasing = false
        if success { dismiss() }
    }}

struct ManageSubscriptionsSheet: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        let vc = UIViewController()
        Task { @MainActor in
            guard let scene = vc.view.window?.windowScene ??
                UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            try? await AppStore.showManageSubscriptions(in: scene)
        }
        return vc
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
