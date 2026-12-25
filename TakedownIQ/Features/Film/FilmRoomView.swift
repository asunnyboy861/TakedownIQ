import SwiftUI
import SwiftData

struct FilmRoomView: View {
    var embedded: Bool = false
    @Query(sort: \BreakdownResult.createdAt, order: .reverse) private var results: [BreakdownResult]
    @State private var showDemo = false
    @State private var showFilm = false
    @State private var showPaywall = false
    @StateObject private var purchaseManager = PurchaseManager.shared

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack { content }
        }
    }

    private var content: some View {
        ZStack {
            Color.matBG.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    if results.isEmpty {
                        emptyState
                    } else {
                        ForEach(results) { result in
                            NavigationLink {
                                BreakdownResultView(result: result)
                            } label: {
                                resultRow(result)
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            showDemo = true
                        } label: {
                            Label("See a sample breakdown", systemImage: "sparkles")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.volt)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 16))
                        }
                    }
                    libraryCard
                }
                .padding(16)
            }
        }
        .navigationTitle("Film Room")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    startFilm()
                } label: {
                    Image(systemName: purchaseManager.isPro ? "camera.fill" : "lock.fill")
                }
                .accessibilityLabel("Film a new match")
            }
        }
        .fullScreenCover(isPresented: $showFilm) { FilmCaptureView() }
        .sheet(isPresented: $showDemo) {
            DemoBreakdownView {
                showDemo = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { startFilm() }
            }
        }
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "film.stack")
                .font(.system(size: 44))
                .foregroundStyle(Color.volt)
            Text("No film yet")
                .font(.title3.weight(.heavy))
            Text("Every breakdown you run is saved here — timestamps, thumbnails and the drill that fixes each moment.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                startFilm()
            } label: {
                Label("FILM MY FIRST MATCH", systemImage: "camera.fill")
            }
            .buttonStyle(VoltButtonStyle())
            Button {
                showDemo = true
            } label: {
                Text("SEE A SAMPLE BREAKDOWN")
                    .font(.system(.headline, weight: .heavy).uppercaseSmallCaps())
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(Color.volt)
                    .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 20))
            }
            Text("AI breakdowns are part of Pro. The sample is free.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .matCard()
    }

    private func startFilm() {
        if purchaseManager.isPro {
            showFilm = true
        } else {
            showPaywall = true
        }
    }

    private func resultRow(_ result: BreakdownResult) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.volt.opacity(0.12))
                    .frame(width: 56, height: 56)
                Image(systemName: result.status == .done ? "film.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(result.status == .done ? Color.volt : Color.matChance)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(result.summary.isEmpty ? statusTitle(result.status) : result.summary)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    Text(result.createdAt, style: .date)
                    Text("·")
                    Text("\(result.sortedEvents.count) moments")
                    if let first = result.topDrillIDs.first,
                       let tech = TechniqueLibrary.technique(forID: first) {
                        Text("·")
                        Text(tech.title)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 18))
    }

    private var libraryCard: some View {
        NavigationLink {
            LibraryView(embedded: true)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "books.vertical.fill")
                    .foregroundStyle(Color.volt)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Technique Library")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text("44 folkstyle cards — steps, cues, common mistakes")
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

    private func statusTitle(_ status: BreakdownStatus) -> String {
        switch status {
        case .queued, .running: "Breakdown in progress"
        case .failed: "Breakdown failed — nothing was used, tap to try again"
        case .done: "Breakdown"
        }
    }
}
