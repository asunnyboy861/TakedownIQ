import SwiftUI
import SwiftData

struct RootTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var profiles: [UserProfile]
    @State private var showPaywall = false

    private var hasOnboarded: Bool { profiles.first?.onboarded ?? false }

    var body: some View {
        Group {
            if hasOnboarded {
                TabView {
                    HomeView(showPaywall: $showPaywall)
                        .tabItem { Label("Home", systemImage: "flame.fill") }
                    PlanView()
                        .tabItem { Label("Plan", systemImage: "checklist") }
                    FilmRoomView()
                        .tabItem { Label("Film Room", systemImage: "film.stack") }
                    WeightView()
                        .tabItem { Label("Safe Cut", systemImage: "scalemass.fill") }
                    SettingsView(showPaywall: $showPaywall)
                        .tabItem { Label("Me", systemImage: "person.crop.circle.fill") }
                }
                .sheet(isPresented: $showPaywall) { PaywallView() }
            } else {
                OnboardingView()
            }
        }
        .background(Color.matBG)
        .onAppear { ensureStreakState() }
        // 回前台就对齐一次购买状态：另一台设备购买 / 延后批准 / 退款都会在这里反映出来。
        .onChange(of: scenePhase) { phase in
            guard phase == .active else { return }
            Task { await PurchaseManager.shared.refreshIfStale(maxAge: 30) }
        }
    }

    private func ensureStreakState() {
        let descriptor = FetchDescriptor<StreakState>()
        if (try? modelContext.fetchCount(descriptor)) == 0 {
            modelContext.insert(StreakState())
        }
    }
}
