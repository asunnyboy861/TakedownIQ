import SwiftUI

/// 上传影片前必须看到的第三方 AI 数据共享披露页。
/// `.request` 模式必须由用户点击 ALLOW 才会记录授权；`.info` 模式仅用于设置页查看。
struct AIFilmConsentView: View {
    enum Mode: Equatable {
        case request
        case info
    }

    let mode: Mode
    var onAgree: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.matBG.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        header
                        disclosureCard(
                            icon: "film.stack.fill",
                            tint: .volt,
                            title: "What leaves your device",
                            lines: [
                                "Up to 36 still frames taken from the match video you choose (sent 6 frames per request).",
                                "Your wrestling experience level and focus position from onboarding.",
                                "The optional note you type about where you are in the frame (for example, \"I'm in red\").",
                                "A random device identifier used only for rate limiting and abuse prevention."
                            ]
                        )
                        disclosureCard(
                            icon: "building.2.fill",
                            tint: .matChance,
                            title: "Who receives it",
                            lines: [
                                "Zhipu AI / Z.ai (JINGSHENG HENGXING TECHNOLOGY PTE. LTD., Singapore), the provider of the GLM-5.3-Flash model.",
                                "Requests pass through our Cloudflare-hosted proxy (Cloudflare, Inc.) so the AI API key stays secret. The proxy does not store your frames."
                            ]
                        )
                        disclosureCard(
                            icon: "lock.shield.fill",
                            tint: .matSuccess,
                            title: "What is never sent",
                            lines: [
                                "Your name, email address, or support messages.",
                                "Your body weight, target weight class, or any Apple Health (HealthKit) data.",
                                "Your full video file — frames are extracted on this device and the video stays on it.",
                                "Coach Chat messages — those are handled on-device by Apple Intelligence."
                            ]
                        )
                        disclosureCard(
                            icon: "sparkles",
                            tint: .volt,
                            title: "Why we send it",
                            lines: [
                                "Only to generate your technique breakdown: what happened, why it happened, and which drill fixes it.",
                                "We do not sell your data, use it for advertising, or use your film to train our own models.",
                                "We require our AI provider to protect your data with protections that are the same or equal to our Privacy Policy."
                            ]
                        )

                        if mode == .info, let grantedAt = AIConsent.grantedAt {
                            Label("Permission granted \(grantedAt.formatted(date: .abbreviated, time: .shortened))", systemImage: "checkmark.seal.fill")
                                .font(.caption)
                                .foregroundStyle(Color.matSuccess)
                        }

                        Text("If you are under 18, ask a parent or guardian before allowing your film to be sent.")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        actions

                        Link("Read the full Privacy Policy", destination: AppState.policyBaseURL.appending(path: "privacy.html"))
                            .font(.footnote)
                            .tint(.volt)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(20)
                }
            }
            .navigationTitle(mode == .request ? "AI Film Analysis" : "AI Data Sharing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(mode == .request ? "Not Now" : "Close") { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(mode == .request)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "person.badge.shield.checkmark.fill")
                .font(.system(size: 36))
                .foregroundStyle(Color.volt)
            Text("Your film is analyzed by a third-party AI")
                .font(.title2.weight(.heavy))
            Text("Nothing is sent until you allow it. You can withdraw permission at any time in the Coach tab under AI & Data Sharing.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func disclosureCard(icon: String, tint: Color, title: String, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(tint)
            ForEach(lines, id: \.self) { line in
                HStack(alignment: .top, spacing: 8) {
                    Text("•")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(tint)
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    @ViewBuilder
    private var actions: some View {
        if mode == .request {
            Button {
                AIConsent.grant()
                onAgree()
                dismiss()
            } label: {
                Text("ALLOW AI FILM ANALYSIS")
            }
            .buttonStyle(VoltButtonStyle())

            Button {
                dismiss()
            } label: {
                Text("DON'T ALLOW")
                    .font(.system(.headline, weight: .heavy).uppercaseSmallCaps())
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(.secondary)
                    .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 20))
            }
            .accessibilityHint("Keeps AI film breakdown off. The rest of the app still works.")
        }
    }
}
