import SwiftUI
import SwiftData

struct HomeView: View {
    @EnvironmentObject var filmVM: FilmViewModel
    @Binding var showPaywall: Bool
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]
    @Query private var streaks: [StreakState]
    @Query(sort: \BreakdownResult.createdAt, order: .reverse) private var results: [BreakdownResult]
    @Query(filter: #Predicate<DrillItem> { !$0.done }) private var pendingDrills: [DrillItem]
    @Query(filter: #Predicate<EventObservation> { $0.isFixed }) private var fixedEvents: [EventObservation]
    @Query(filter: #Predicate<EventObservation> { $0.kindRaw == "mistake" }) private var mistakeEvents: [EventObservation]
    @State private var showFilm = false
    @State private var showDemo = false
    @State private var resultToShow: BreakdownResult?
    @StateObject private var purchaseManager = PurchaseManager.shared
    @StateObject private var notifications = NotificationManager.shared

    var body: some View {
        NavigationStack {
            ZStack {
                Color.matBG.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        headerRow
                        filmButton
                        if !purchaseManager.isPro { proFilmCard }
                        previewRow
                        if let latest = results.first { latestBreakdownCard(latest) }
                        drillsPreview
                        seasonRecordCard
                        if !mistakeEvents.isEmpty { fixRateCard }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Takedown IQ")
            .fullScreenCover(isPresented: $showFilm) { FilmCaptureView() }
            .sheet(item: $resultToShow, onDismiss: {
                ReviewPrompter.recordPositiveAction()
            }) { result in
                NavigationStack { BreakdownResultView(result: result) }
            }
            .sheet(isPresented: $showDemo) {
                DemoBreakdownView {
                    if purchaseManager.isPro {
                        showFilm = true
                    } else {
                        showPaywall = true
                    }
                }
            }
            .onReceive(filmVM.$activeResult) { newResult in
                if let newResult {
                    showFilm = false
                    filmVM.activeResult = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                        resultToShow = newResult
                    }
                }
            }
            .task {
                await notifications.refreshAuthorization()
            }
        }
    }

    private var headerRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Label("\(streaks.first?.current ?? 0)", systemImage: "flame.fill")
                    .font(.system(size: 34, weight: .heavy))
                    .foregroundStyle(Color.volt)
                    .accessibilityLabel("Current streak \(streaks.first?.current ?? 0) days")
                Text("day streak · best \(streaks.first?.best ?? 0)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                showPaywall = true
            } label: {
                Text(purchaseManager.isPro ? "PRO" : "GET PRO")
                    .font(.caption2.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(purchaseManager.isPro ? Color.volt : Color.matSurface, in: Capsule())
                    .foregroundStyle(purchaseManager.isPro ? .black : Color.volt)
            }
            .accessibilityLabel(purchaseManager.isPro ? "Pro active" : "See Pro plans")
        }
    }

    private var filmButton: some View {
        Button {
            if purchaseManager.isPro {
                showFilm = true
            } else {
                showPaywall = true
            }
        } label: {
            VStack(spacing: 4) {
                HStack(spacing: 10) {
                    Image(systemName: purchaseManager.isPro ? "camera.fill" : "lock.fill")
                    Text("FILM IT")
                }
                Text(purchaseManager.isPro ? "AI breakdown" : "Pro · AI breakdown")
                    .font(.system(size: 12, weight: .semibold))
                    .opacity(0.75)
            }
        }
        .buttonStyle(VoltButtonStyle())
        .frame(height: 112)
        .accessibilityLabel("Film it")
        .accessibilityHint(purchaseManager.isPro ? "Film or pick a match video for AI breakdown" : "AI breakdown is part of Pro. Opens plans.")
    }

    private var proFilmCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("AI FILM BREAKDOWN")
                    .font(.caption.bold())
                    .foregroundStyle(Color.volt)
                Spacer()
                Text("PRO")
                    .font(.caption2.bold())
                    .foregroundStyle(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.volt, in: Capsule())
            }
            Text("Film a match and get timestamps, thumbnails, confidence and the drill that fixes each moment.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 14) {
                Button {
                    showPaywall = true
                } label: {
                    Text("SEE PLANS")
                        .font(.caption.bold())
                        .foregroundStyle(Color.volt)
                }
                Button {
                    showDemo = true
                } label: {
                    Text("WATCH SAMPLE")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private var previewRow: some View {
        Button {
            showDemo = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.volt)
                VStack(alignment: .leading, spacing: 2) {
                    Text("See a sample breakdown")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("10 seconds. No video needed.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.volt)
            }
            .matCard()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("See a sample breakdown")
    }

    private func latestBreakdownCard(_ result: BreakdownResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("LAST BREAKDOWN")
                    .font(.caption.bold())
                    .foregroundStyle(Color.volt)
                Spacer()
                Text(result.createdAt, style: .date)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(result.summary.isEmpty ? "Breakdown saved." : result.summary)
                .font(.subheadline)
                .lineLimit(3)
            HStack {
                Button {
                    resultToShow = result
                } label: {
                    Text("OPEN")
                        .font(.caption.bold())
                        .foregroundStyle(Color.volt)
                }
                Spacer()
                NavigationLink {
                    FilmRoomView(embedded: true)
                } label: {
                    Text("Film Room (\(results.count))")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private var drillsPreview: some View {
        NavigationLink {
            PlanView(embedded: true)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("TODAY'S DRILLS")
                        .font(.caption.bold())
                        .foregroundStyle(Color.volt)
                    Spacer()
                    Text("Open plan")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                if pendingDrills.isEmpty {
                    Text("All drills done. Tomorrow's plan is loading.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(pendingDrills.sorted { $0.order < $1.order }.prefix(3)) { drill in
                        HStack {
                            Image(systemName: "circle")
                                .foregroundStyle(Color.volt)
                            Text(drill.title)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(drill.minutes) min")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .matCard()
        }
        .buttonStyle(.plain)
    }

    private var seasonRecordCard: some View {
        NavigationLink {
            StatsView(embedded: true)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "chart.bar.fill")
                    .foregroundStyle(Color.volt)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Season record")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("Log results, track win % and milestones")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .matCard()
        }
        .buttonStyle(.plain)
    }

    private var fixRateCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("FIX RATE")
                .font(.caption.bold())
                .foregroundStyle(Color.volt)
            Text("Fixed \(fixedEvents.count) of \(mistakeEvents.count) mistakes")
                .font(.system(.title2, weight: .heavy))
            Text("Mark mistakes fixed on your breakdown cards as you drill them.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }
}
