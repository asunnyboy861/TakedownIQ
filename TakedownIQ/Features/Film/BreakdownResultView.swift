import SwiftUI
import SwiftData
import AVKit

struct BreakdownResultView: View {
    @Environment(\.modelContext) private var modelContext
    let result: BreakdownResult
    @State private var seekTarget: Double?
    @State private var showDrillAdded = false
    @State private var showPaywall = false
    @State private var player: AVPlayer?
    @StateObject private var purchaseManager = PurchaseManager.shared

    var body: some View {
        ZStack {
            Color.matBG.ignoresSafeArea()
            VStack(spacing: 0) {
                if let player, player.currentItem != nil {
                    VideoPlayerContainer(player: player, seekTo: $seekTarget)
                        .frame(height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                }
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        summaryCard
                        ForEach(result.sortedEvents) { event in
                            EventCard(event: event) {
                                seekTarget = event.t
                            }
                        }
                        if result.sortedEvents.isEmpty {
                            emptyCard
                        }
                        if !purchaseManager.isPro {
                            upgradeCard
                        }
                    }
                    .padding(16)
                }
                addButton
            }
            if showDrillAdded {
                VStack {
                    Spacer()
                    Text("ADDED TO TODAY'S DRILLS")
                        .font(.system(.headline, weight: .heavy).uppercaseSmallCaps())
                        .padding(14)
                        .background(Color.volt, in: RoundedRectangle(cornerRadius: 14))
                        .foregroundStyle(Color.black)
                        .padding(.bottom, 90)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .animation(.spring(duration: 0.35), value: showDrillAdded)
        .onAppear {
            if player == nil {
                player = makePlayer()
            }
        }
        .onDisappear { player?.pause() }
        .sheet(isPresented: $showPaywall) { PaywallView() }
    }

    private func makePlayer() -> AVPlayer? {
        guard let path = result.videoLocalPath else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(path)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return AVPlayer(url: url)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(result.status == .failed ? "BREAKDOWN INTERRUPTED" : "COACH TD'S TAKE")
                    .font(.caption.bold())
                    .foregroundStyle(result.status == .failed ? Color.matChance : Color.volt)
                Spacer()
                if !result.sortedEvents.isEmpty {
                    Button {
                        share()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(Color.volt)
                    }
                    .accessibilityLabel("Share this breakdown")
                }
            }
            Text(result.summary.isEmpty ? "Analyzing..." : result.summary)
                .font(.body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private var upgradeCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("KEEP GOING")
                .font(.caption.bold())
                .foregroundStyle(Color.volt)
            Text("Pro keeps the breakdowns coming all season: unlimited AI film study, full Safe Cut and unlimited Coach TD chat.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button {
                showPaywall = true
            } label: {
                Text("SEE PLANS")
                    .font(.caption.bold())
                    .foregroundStyle(Color.volt)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private func share() {
        let card = BreakdownShareCard(result: result)
        let renderer = ImageRenderer(content: card.frame(width: 340).background(Color.matBG))
        renderer.scale = 2
        guard let image = renderer.uiImage else { return }
        let activityVC = UIActivityViewController(
            activityItems: [image, "Takedown IQ — my AI film breakdown."],
            applicationActivities: nil
        )
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
            .first?.present(activityVC, animated: true)
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: result.status == .failed ? "wifi.exclamationmark" : "eye.trianglebadge.exclamationmark")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(result.status == .failed ? "This one didn't finish." : "Even the ref needs a break.")
                .font(.headline)
            Text(result.status == .failed
                 ? "The cloud call dropped before the breakdown finished. Nothing was used — film it again from the Film Room."
                 : "No clear technique moments found in this film. Try a tighter angle at hip height next time.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .matCard()
    }

    private var addButton: some View {
        Button {
            addTopDrills()
        } label: {
            Label("ADD TO TODAY'S DRILLS", systemImage: "plus")
        }
        .buttonStyle(VoltButtonStyle())
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .disabled(result.topDrillIDs.isEmpty)
        .opacity(result.topDrillIDs.isEmpty ? 0.5 : 1)
    }

    private func addTopDrills() {
        let today = Calendar.current.startOfDay(for: .now)
        let drafts = PlanTemplates.drillsFromPrescriptions(result.topDrillIDs)
        for (index, draft) in drafts.enumerated() {
            let item = DrillItem()
            item.day = today
            item.title = draft.title
            item.minutes = draft.minutes
            item.focusRaw = draft.focus
            item.cue = draft.cue
            item.order = -100 + index
            item.sourceBreakdownID = result.id.uuidString
            modelContext.insert(item)
        }
        try? modelContext.save()
        showDrillAdded = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { showDrillAdded = false }
    }
}

private extension AVPlayer {
    var currentItemNil: Bool { currentItem == nil }
}

struct BreakdownShareCard: View {
    let result: BreakdownResult

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "bolt.shield.fill")
                    .foregroundStyle(Color.volt)
                Text("TAKEDOWN IQ")
                    .font(.caption.bold())
                    .foregroundStyle(Color.volt)
                Spacer()
                Text("AI FILM BREAKDOWN")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(result.summary.isEmpty ? "Film breakdown" : result.summary)
                .font(.headline)
                .lineLimit(5)
            ForEach(result.sortedEvents.prefix(3)) { event in
                HStack(spacing: 8) {
                    KindBadge(kind: event.kind)
                    Text(shareTime(event.t))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text(event.title)
                        .font(.caption)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
            }
            Text("Film it. Fix it. Win.")
                .font(.caption2.italic())
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 20))
    }

    private func shareTime(_ t: Double) -> String {
        String(format: "%d:%02d", Int(t) / 60, Int(t) % 60)
    }
}

struct EventCard: View {
    @Environment(\.modelContext) private var modelContext
    let event: EventObservation
    let onSeek: () -> Void

    var body: some View {
        Button(action: onSeek) {
            HStack(spacing: 12) {
                thumbnail
                VStack(alignment: .leading, spacing: 4) {
                    if event.unclear || event.confidence < 0.6 {
                        unclearContent
                    } else {
                        Text(event.title)
                            .font(.headline)
                            .multilineTextAlignment(.leading)
                        Text("WHERE: \(event.whereText)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("WHY: \(event.whyText)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        prescriptionRow
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    KindBadge(kind: event.kind)
                    Text(timeString(event.t))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if !event.unclear {
                        Text("conf \(Int(event.confidence * 100))%")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(12)
            .background(
                event.unclear || event.confidence < 0.6
                    ? AnyShapeStyle(Color.matSurface.opacity(0.5))
                    : AnyShapeStyle(Color.matSurface),
                in: RoundedRectangle(cornerRadius: 16)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: event.unclear ? [5, 4] : []))
                    .foregroundStyle(event.unclear ? Color.matChance.opacity(0.6) : Color.white.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(event.kind.rawValue) at \(timeString(event.t)): \(event.unclear ? "unclear angle" : event.title)")
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let path = event.thumbPath, let url = FrameStore.url(for: path),
           let uiImage = UIImage(contentsOfFile: url.path) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white.opacity(0.05))
                .frame(width: 72, height: 72)
                .overlay(Image(systemName: "film").foregroundStyle(.secondary))
        }
    }

    private var unclearContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Tough angle — I can't call this one")
                .font(.headline)
            Text("Next time film from hip height, landscape, with your whole body in frame.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var prescriptionRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "arrow.uturn.forward.circle.fill")
                .foregroundStyle(Color.volt)
            Text(prescription)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.volt)
            Spacer()
            Button {
                event.isFixed = true
                try? modelContext.save()
            } label: {
                Image(systemName: event.isFixed ? "checkmark.seal.fill" : "checkmark.seal")
                    .foregroundStyle(event.isFixed ? Color.matSuccess : .secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(event.isFixed ? "Marked as fixed" : "Mark as fixed")
        }
    }

    private var prescription: String {
        if let tech = TechniqueLibrary.technique(forID: event.drillID) {
            return "NEXT: \(tech.title)"
        }
        return "NEXT: Re-attack drill"
    }

    private func timeString(_ t: Double) -> String {
        String(format: "%d:%05.2f", Int(t) / 60, t.truncatingRemainder(dividingBy: 60))
    }
}

struct VideoPlayerContainer: UIViewControllerRepresentable {
    let player: AVPlayer
    @Binding var seekTo: Double?

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player
        vc.videoGravity = .resizeAspect
        return vc
    }

    func updateUIViewController(_ vc: AVPlayerViewController, context: Context) {
        guard let target = seekTo else { return }
        seekTo = nil
        let time = CMTime(seconds: max(target - 0.3, 0), preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
            player.rate = 0.5
        }
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator {
        var parent: VideoPlayerContainer
        init(parent: VideoPlayerContainer) { self.parent = parent }
    }
}
