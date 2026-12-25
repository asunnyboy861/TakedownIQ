import SwiftUI
import SwiftData
import StoreKit
import UIKit

struct SettingsView: View {
    @Binding var showPaywall: Bool
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]
    @StateObject private var purchaseManager = PurchaseManager.shared
    @StateObject private var notifications = NotificationManager.shared
    @State private var showCoachChat = false
    @State private var showHealthKitInfo = false
    @State private var healthKitToggle = false
    @State private var showAIConsent = false
    @State private var aiConsentMode: AIFilmConsentView.Mode = .request
    @State private var aiConsentGranted = AIConsent.isGranted

    @AppStorage("notif.daily.enabled") private var dailyReminderEnabled = false
    @AppStorage("notif.daily.minutes") private var dailyReminderMinutes = 17 * 60 + 30
    @AppStorage("notif.weekly.enabled") private var weeklyReminderEnabled = false

    var body: some View {
        NavigationStack {
            Form {
                coachSection
                proSection
                aiDataSection
                reminderSection
                healthSection
                preferencesSection
                legalSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .background(Color.matBG)
            .tint(.volt)
            .navigationTitle("Me")
            .sheet(isPresented: $showCoachChat) { CoachChatView() }
            .sheet(isPresented: $showHealthKitInfo) { HealthKitInfoView() }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(isPresented: $showAIConsent) {
                AIFilmConsentView(mode: aiConsentMode) {
                    aiConsentGranted = AIConsent.isGranted
                }
            }
            .onChange(of: showAIConsent) { isShown in
                if !isShown { aiConsentGranted = AIConsent.isGranted }
            }
            .onAppear {
                healthKitToggle = profiles.first?.healthKitEnabled ?? false
                aiConsentGranted = AIConsent.isGranted
                Task { await notifications.refreshAuthorization() }
            }
        }
    }

    private var coachSection: some View {
        Section("Training") {
            Button {
                showCoachChat = true
            } label: {
                Label("Ask Coach TD", systemImage: "bubble.left.and.text.bubble.right.fill")
                    .foregroundStyle(Color.volt)
            }
            NavigationLink {
                LibraryView(embedded: true)
            } label: {
                Label("Technique Library", systemImage: "books.vertical.fill")
            }
            NavigationLink {
                StatsView(embedded: true)
            } label: {
                Label("Match Log & Stats", systemImage: "chart.bar.fill")
            }
            NavigationLink {
                WeightView(embedded: true)
            } label: {
                Label("Safe Cut", systemImage: "scalemass.fill")
            }
        }
    }

    private var aiDataSection: some View {
        Section {
            HStack {
                Image(systemName: aiConsentGranted ? "checkmark.shield.fill" : "xmark.shield.fill")
                    .font(.title2)
                    .foregroundStyle(aiConsentGranted ? Color.matSuccess : Color.matChance)
                VStack(alignment: .leading, spacing: 2) {
                    Text(aiConsentGranted ? "Third-party AI analysis: On" : "Third-party AI analysis: Off")
                        .font(.headline)
                    Text("Zhipu AI / Z.ai · GLM-5.3-Flash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 2)

            Button {
                aiConsentMode = aiConsentGranted ? .info : .request
                showAIConsent = true
            } label: {
                Label(aiConsentGranted ? "What data is shared" : "Review & allow AI analysis", systemImage: "info.circle")
                    .foregroundStyle(Color.volt)
            }

            if aiConsentGranted {
                Button(role: .destructive) {
                    AIConsent.withdraw()
                    aiConsentGranted = false
                } label: {
                    Label("Withdraw AI consent", systemImage: "hand.raised.slash.fill")
                }
            }
        } header: {
            Text("AI & Data Sharing")
        } footer: {
            Text("Film breakdown sends up to 36 still frames, your wrestling level and focus, an optional note, and a random device ID to Zhipu AI / Z.ai through our Cloudflare-hosted proxy. We never send your name, email, weight, or Apple Health data. Withdrawing consent stops all future AI requests; the rest of the app still works.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var proSection: some View {
        Section("Takedown IQ Pro") {
            if purchaseManager.isPro {
                Label("Pro active — thanks for backing the app!", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(Color.matSuccess)
                Text(purchaseManager.entitlementSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Button {
                    showPaywall = true
                } label: {
                    Label("Unlock unlimited AI breakdowns · Season Pass", systemImage: "bolt.fill")
                        .foregroundStyle(Color.volt)
                }
            }
            Button("Restore Purchases") {
                Task { await purchaseManager.restorePurchases() }
            }
            if let message = purchaseManager.restoreMessage {
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Button("Manage Subscription") { showManageSubscriptions() }
        }
    }

    private var reminderSection: some View {
        Section {
            Toggle(isOn: $dailyReminderEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily drill reminder")
                    Text("One nudge to finish today's plan")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .onChange(of: dailyReminderEnabled) { enabled in
                Task {
                    await notifications.applyDailyDrill(
                        enabled: enabled,
                        hour: dailyReminderMinutes / 60,
                        minute: dailyReminderMinutes % 60
                    )
                }
            }

            if dailyReminderEnabled {
                DatePicker("Reminder time", selection: dailyTimeBinding, displayedComponents: .hourAndMinute)
            }

            Toggle(isOn: $weeklyReminderEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sunday weigh-in reminder")
                    Text("Keeps the Safe Cut curve honest")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .onChange(of: weeklyReminderEnabled) { enabled in
                Task {
                    await notifications.applyWeeklyWeighIn(enabled: enabled, weekday: 1, hour: 9, minute: 0)
                }
            }

            if !notifications.authorized && (dailyReminderEnabled || weeklyReminderEnabled) {
                Button {
                    openSystemSettings()
                } label: {
                    Label("Notifications are off — open Settings", systemImage: "bell.slash.fill")
                        .foregroundStyle(Color.matChance)
                }
            }
        } header: {
            Text("Reminders")
        } footer: {
            Text("Local notifications only. No push server, no marketing messages.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var healthSection: some View {
        Section {
            HStack {
                Image(systemName: "heart.circle.fill").foregroundStyle(.red).font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("HealthKit Integration").font(.headline)
                    Text("Read weight from Apple Health via HealthKit").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { showHealthKitInfo = true } label: {
                    Text("Learn More").font(.caption).foregroundStyle(.blue)
                }.buttonStyle(.plain)
            }.padding(.vertical, 2)
            Toggle("Sync weigh-ins to HealthKit", isOn: $healthKitToggle)
                .onChange(of: healthKitToggle) { enabled in
                    profiles.first?.healthKitEnabled = enabled
                    try? modelContext.save()
                    if enabled {
                        Task { _ = await HealthKitWeightService.shared.requestAuthorization() }
                    }
                }
        } header: {
            HStack {
                Text("Apple Health (HealthKit)")
                Spacer()
                Image(systemName: "heart.text.square.fill").foregroundStyle(.red)
            }
        } footer: {
            Text("This app uses the HealthKit framework to read your body weight from the Apple Health app (read-only) to keep your weight cut inside the safe curve. This requires your explicit permission. No health data is written to HealthKit.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var preferencesSection: some View {
        Section("Preferences") {
            Toggle("Use kilograms (kg)", isOn: Binding(
                get: { profiles.first?.usesMetric ?? false },
                set: { newValue in
                    profiles.first?.usesMetric = newValue
                    try? modelContext.save()
                }
            ))
        }
    }

    private var legalSection: some View {
        Section("Legal & Support") {
            Link(destination: AppState.policyBaseURL.appending(path: "support.html")) {
                Label("Support", systemImage: "questionmark.circle")
            }
            NavigationLink {
                ContactSupportView()
            } label: {
                Label("Contact Support", systemImage: "envelope")
            }
            NavigationLink {
                DiagnosticsView()
            } label: {
                Label("Diagnostics", systemImage: "stethoscope")
            }
            Link(destination: AppState.policyBaseURL.appending(path: "privacy.html")) {
                Label("Privacy Policy", systemImage: "hand.raised")
            }
            Link(destination: AppState.policyBaseURL.appending(path: "terms.html")) {
                Label("Terms of Use", systemImage: "doc.text")
            }
        }
    }

    private var aboutSection: some View {
        Section {
            Text("13+ · Safe Cut content is educational, not medical advice. Never restrict fluids to make weight.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        } footer: {
            Text(AppState.appVersion)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var dailyTimeBinding: Binding<Date> {
        Binding(
            get: {
                let calendar = Calendar.current
                let start = calendar.startOfDay(for: .now)
                return calendar.date(byAdding: .minute, value: dailyReminderMinutes, to: start) ?? .now
            },
            set: { newValue in
                let calendar = Calendar.current
                let parts = calendar.dateComponents([.hour, .minute], from: newValue)
                dailyReminderMinutes = (parts.hour ?? 17) * 60 + (parts.minute ?? 30)
                Task {
                    await notifications.applyDailyDrill(
                        enabled: dailyReminderEnabled,
                        hour: parts.hour ?? 17,
                        minute: parts.minute ?? 30
                    )
                }
            }
        )
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func showManageSubscriptions() {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        Task { try? await AppStore.showManageSubscriptions(in: scene) }
    }
}
