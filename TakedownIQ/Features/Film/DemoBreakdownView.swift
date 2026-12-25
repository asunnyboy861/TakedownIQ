import SwiftUI
import SwiftData

struct DemoBreakdownView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var added = false
    var onStartFilm: (() -> Void)?
    var showsAddButton: Bool = true

    private let demo = DemoBreakdown.sample

    var body: some View {
        NavigationStack {
            ZStack {
                Color.matBG.ignoresSafeArea()
                VStack(spacing: 0) {
                    sampleBanner
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 12) {
                            summaryCard
                            ForEach(demo.events) { event in
                                eventCard(event)
                            }
                            proNote
                        }
                        .padding(16)
                    }
                    footer
                }
                if added {
                    VStack {
                        Spacer()
                        Text("ADDED TO TODAY'S DRILLS")
                            .font(.system(.headline, weight: .heavy).uppercaseSmallCaps())
                            .padding(14)
                            .background(Color.volt, in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(Color.black)
                            .padding(.bottom, 92)
                    }
                }
            }
            .navigationTitle("Sample Breakdown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .animation(.spring(duration: 0.35), value: added)
        }
    }

    private var sampleBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .foregroundStyle(Color.volt)
            Text("SAMPLE MATCH · 2:05 · demo data, not your film")
                .font(.caption.bold())
                .foregroundStyle(Color.volt)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.volt.opacity(0.12))
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("COACH TD'S TAKE")
                .font(.caption.bold())
                .foregroundStyle(Color.volt)
            Text(demo.summary)
                .font(.body)
            Text("Every note below is tied to a timestamp. Tap one in your own breakdown to jump straight to that second.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private func eventCard(_ event: DemoEvent) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.white.opacity(0.05))
                    .frame(width: 72, height: 72)
                VStack(spacing: 4) {
                    Image(systemName: icon(for: event.kind))
                        .font(.title3)
                        .foregroundStyle(color(for: event.kind))
                    Text(timeString(event.t))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.headline)
                    .multilineTextAlignment(.leading)
                Text("WHERE: \(event.whereText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("WHY: \(event.whyText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Image(systemName: "arrow.uturn.forward.circle.fill")
                        .foregroundStyle(Color.volt)
                    Text("NEXT: \(drillTitle(event.drillID))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.volt)
                    Spacer()
                    Text("conf \(Int(event.confidence * 100))%")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .topTrailing) {
            KindBadge(kind: event.kind)
                .padding(8)
        }
    }

    private var proNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("YOUR FILM, SAME FORMAT")
                .font(.caption.bold())
                .foregroundStyle(Color.volt)
            Text("Film a match or practice round and Pro gives you timestamps, thumbnails, confidence and the drill that fixes each moment.")
                .font(.subheadline)
            Text("AI film breakdown is part of Pro: Season Pass ($19.99, one 90-day season) or Annual with a 7-day free trial for eligible new subscribers.")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if showsAddButton {
                Button {
                    addDrills()
                } label: {
                    Label(added ? "ADDED" : "ADD THESE 4 DRILLS", systemImage: added ? "checkmark" : "plus")
                }
                .buttonStyle(VoltButtonStyle())
                .disabled(added)
            }

            if let onStartFilm {
                Button {
                    dismiss()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onStartFilm() }
                } label: {
                    Text("FILM MY OWN MATCH")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.volt)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .background(Color.matBG)
    }

    private func addDrills() {
        let today = Calendar.current.startOfDay(for: .now)
        let ids = demo.events.map(\.drillID)
        let drafts = PlanTemplates.drillsFromPrescriptions(ids)
        for (index, draft) in drafts.enumerated() {
            let item = DrillItem()
            item.day = today
            item.title = draft.title
            item.minutes = draft.minutes
            item.focusRaw = draft.focus
            item.cue = draft.cue
            item.order = -200 + index
            modelContext.insert(item)
        }
        try? modelContext.save()
        added = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func drillTitle(_ id: String) -> String {
        TechniqueLibrary.technique(forID: id)?.title ?? "Re-attack drill"
    }

    private func color(for kind: EventKind) -> Color {
        switch kind {
        case .good: .matSuccess
        case .mistake: .matDanger
        case .chance: .matChance
        }
    }

    private func icon(for kind: EventKind) -> String {
        switch kind {
        case .good: "hand.thumbsup.fill"
        case .mistake: "exclamationmark.triangle.fill"
        case .chance: "bolt.fill"
        }
    }

    private func timeString(_ t: Double) -> String {
        String(format: "%d:%05.2f", Int(t) / 60, t.truncatingRemainder(dividingBy: 60))
    }
}
