import SwiftUI
import UIKit

/// 本机诊断信息：给用户/客服看"到底是没买、服务端没确认、还是没网"。
/// 全部内容只在本机展示，不上传、不落盘；不含影片画面、不含 JWS 全文。
struct DiagnosticsView: View {
    @StateObject private var purchaseManager = PurchaseManager.shared
    @StateObject private var aiDiagnostics = AIDiagnostics.shared
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.matBG.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        purchaseCard
                        aiCard
                        deviceCard
                        copyButton
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var purchaseCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("PURCHASE")
                .font(.caption.bold())
                .foregroundStyle(Color.volt)
            row("Status", purchaseManager.isPro ? "Active" : "No active purchase")
            row("Entitlement", purchaseManager.entitlementSummary)
            row("Credential", purchaseManager.entitlementJWS == nil ? "Not available" : "Signed receipt ready")
            row("Purchases loaded", purchaseManager.products.isEmpty ? "No" : "Yes (\(purchaseManager.products.count))")
            if let message = purchaseManager.restoreMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                Button("Refresh") {
                    Task { await purchaseManager.refreshEntitlements() }
                }
                .buttonStyle(.bordered)
                .tint(.volt)
                Button("Restore Purchases") {
                    Task { await purchaseManager.restorePurchases() }
                }
                .buttonStyle(.borderedProminent)
                .tint(.volt)
                .foregroundStyle(.black)
            }
            .font(.caption.bold())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private var aiCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("AI FILM ANALYSIS")
                .font(.caption.bold())
                .foregroundStyle(Color.volt)
            row("Consent", AIConsent.isGranted ? "Granted \(AIConsent.grantedAt?.formatted(date: .abbreviated, time: .shortened) ?? "")" : "Not granted")
            row("Last cloud request", aiDiagnostics.statusLine)
            Text("If Status above says Active but the last cloud request shows HTTP 401, send us this screen — your purchase is fine, the server needs to re-check the receipt.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("APP")
                .font(.caption.bold())
                .foregroundStyle(Color.volt)
            row("Version", AppState.appVersion)
            row("Device ID", String(AppState.deviceID.prefix(8)) + "…")
            row("iOS", UIDevice.current.systemVersion)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = report
            copied = true
        } label: {
            Label(copied ? "Copied" : "COPY FOR SUPPORT", systemImage: copied ? "checkmark" : "doc.on.doc")
                .font(.system(.subheadline, weight: .heavy))
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 16))
                .foregroundStyle(Color.volt)
        }
        .buttonStyle(.plain)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.trailing)
        }
    }

    private var report: String {
        """
        Takedown IQ diagnostics
        \(AppState.appVersion)
        iOS \(UIDevice.current.systemVersion)
        Purchase: \(purchaseManager.isPro ? "Active" : "None")
        Entitlement: \(purchaseManager.entitlementSummary)
        Credential: \(purchaseManager.entitlementJWS == nil ? "not available" : "ready")
        AI consent: \(AIConsent.isGranted ? "granted" : "not granted")
        Last cloud request: \(aiDiagnostics.statusLine)
        Device: \(String(AppState.deviceID.prefix(8)))…
        """
    }
}
