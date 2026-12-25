import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation

struct FilmCaptureView: View {
    @EnvironmentObject private var filmVM: FilmViewModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [UserProfile]
    @StateObject private var purchaseManager = PurchaseManager.shared

    @State private var pickedItem: PhotosPickerItem?
    @State private var identity: String = ""
    @State private var showCamera = false
    @State private var cameraError: String?
    @State private var showAIConsent = false
    @State private var showPaywall = false
    @State private var lastURL: URL?
    @State private var pendingAction: PendingAction?
    @State private var aiConsentMode: AIFilmConsentView.Mode = .request

    private enum PendingAction: Equatable {
        case camera
        case library
        case video(URL)
    }

    let identities = ["Close-up (near camera)", "I'm in red", "I'm in blue", "Solo drill on mirror"]

    init() {
        _filmVM = EnvironmentObject()
        _modelContext = Environment(\.modelContext)
        _dismiss = Environment(\.dismiss)
        _profiles = Query()
        _purchaseManager = StateObject(wrappedValue: PurchaseManager.shared)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.matBG.ignoresSafeArea()
                VStack(spacing: 16) {
                    if filmVM.isProcessing {
                        processingCard
                    } else if !purchaseManager.isPro {
                        proGate
                    } else {
                        pickerSection
                        identitySection
                        coachingBanner
                        privacyNote
                    }
                    if let error = filmVM.errorText {
                        errorCard(error)
                    }
                    Spacer()
                }
                .padding(20)
            }
            .navigationTitle("Film It")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
            .photosPicker(isPresented: $showPicker, selection: $pickedItem, matching: .videos)
            .onChange(of: pickedItem) { newItem in
                guard let newItem else { return }
                Task {
                    if let url = try? await newItem.loadTransferable(type: URL.self) {
                        handleVideo(url: url)
                    } else if let data = try? await newItem.loadTransferable(type: Data.self) {
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("picked-\(UUID().uuidString).mov")
                        try? data.write(to: url)
                        handleVideo(url: url)
                    }
                }
                pickedItem = nil
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraCaptureView { url in
                    showCamera = false
                    if let url { handleVideo(url: url) }
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showAIConsent) {
                AIFilmConsentView(mode: aiConsentMode) {
                    schedulePendingAction()
                }
            }
            .sheet(isPresented: $showPaywall) {
                PaywallView()
            }
            .task {
                // 进页面先对齐一次购买状态：从别的设备购买 / 延后批准的交易可能刚生效。
                await purchaseManager.refreshIfStale()
            }
        }
    }

    @State private var showPicker = false

    private var pickerSection: some View {
        VStack(spacing: 12) {
            Button {
                begin(.camera)
            } label: {
                Label("FILM A MATCH", systemImage: "camera.fill")
            }
            .buttonStyle(VoltButtonStyle())
            .accessibilityHint("Opens the camera. Phone low, landscape, whole body in frame.")

            Button {
                begin(.library)
            } label: {
                Label("CHOOSE FROM LIBRARY", systemImage: "photo.stack.fill")
                    .font(.system(.headline, weight: .heavy).uppercaseSmallCaps())
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 20))
            }
            .foregroundStyle(Color.volt)
        }
    }

    private var privacyNote: some View {
        Button {
            pendingAction = nil
            presentConsent()
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle")
                Text("Coach TD's film breakdown uses Zhipu AI / Z.ai. You approve what is sent before any frame leaves this device.")
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
    }

    private var identitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Where are you in the frame? (optional)")
                .font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(identities, id: \.self) { option in
                    Button {
                        identity = (identity == option) ? "" : option
                    } label: {
                        Text(option)
                            .font(.caption)
                            .padding(10)
                            .frame(maxWidth: .infinity)
                            .background(identity == option ? Color.volt.opacity(0.15) : Color.matSurface, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(identity == option ? Color.volt : Color.white.opacity(0.08), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.primary)
                }
            }
            Text("This note is sent with your film frames to the AI service.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var coachingBanner: some View {
        Label("Phone low (hip height) · landscape · whole body in frame", systemImage: "camera.badge.ellipsis")
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(10)
            .background(Color.matSurface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
    }

    private var processingCard: some View {
        VStack(spacing: 16) {
            ProgressView()
                .tint(.volt)
                .scaleEffect(1.6)
            Text(filmVM.progressStage)
                .font(.headline)
            Text(filmVM.memeLine)
                .font(.subheadline)
                .foregroundStyle(Color.volt)
                .italic()
            Button("Cancel") { filmVM.cancel() }
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .matCard()
    }

    private func errorCard(_ text: String) -> some View {
        VStack(spacing: 10) {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(Color.matChance)
                .multilineTextAlignment(.leading)
            HStack(spacing: 12) {
                if let lastURL {
                    Button("RETRY") {
                        filmVM.errorText = nil
                        handleVideoApproved(lastURL)
                    }
                    .buttonStyle(.bordered)
                    .tint(.volt)
                }
                // 已付费用户只给"恢复购买"，永不出现购买字样（1.0.3 的致命体验问题）。
                if filmVM.needsRestore || !purchaseManager.isPro {
                    Button("RESTORE PURCHASES") {
                        filmVM.errorText = nil
                        Task {
                            await purchaseManager.restorePurchases()
                            if purchaseManager.isPro { filmVM.needsRestore = false }
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(.volt)
                }
                if filmVM.needsUpgrade && !purchaseManager.isPro {
                    Button("UNLOCK THE SEASON") {
                        filmVM.errorText = nil
                        showPaywall = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.volt)
                    .foregroundStyle(.black)
                }
            }
            if let message = purchaseManager.restoreMessage, filmVM.needsRestore {
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private func begin(_ action: PendingAction) {
        guard canUseAI else {
            showPaywall = true
            return
        }
        filmVM.errorText = nil
        filmVM.needsUpgrade = false
        if AIConsent.isGranted {
            perform(action)
        } else {
            pendingAction = action
            presentConsent()
        }
    }

    private var canUseAI: Bool {
        purchaseManager.isPro
    }

    private var proGate: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("AI film breakdown is part of Pro", systemImage: "lock.fill")
                .font(.headline)
                .foregroundStyle(Color.volt)
            Text("Season Pass covers one 90-day season, no auto-renewal. Already bought it? Restore below — you won't be charged again.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button {
                showPaywall = true
            } label: {
                Text("SEE PLANS")
            }
            .buttonStyle(VoltButtonStyle())

            Button {
                Task { await purchaseManager.restorePurchases() }
            } label: {
                Text("ALREADY BOUGHT? RESTORE PURCHASES")
                    .font(.system(.subheadline, weight: .heavy))
                    .foregroundStyle(Color.volt)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 16))
            }

            if let message = purchaseManager.restoreMessage {
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .matCard()
    }

    private func presentConsent() {
        aiConsentMode = AIConsent.isGranted ? .info : .request
        showAIConsent = true
    }

    private func schedulePendingAction() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        // 等同意页真正 dismiss 后再弹出相机/相册，避免两个 presentation 冲突。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            perform(action)
        }
    }

    private func perform(_ action: PendingAction) {
        switch action {
        case .camera:
            showCamera = true
        case .library:
            showPicker = true
        case .video(let url):
            handleVideoApproved(url)
        }
    }

    private func handleVideo(url: URL) {
        guard AIConsent.isGranted else {
            pendingAction = .video(url)
            presentConsent()
            return
        }
        handleVideoApproved(url)
    }

    private func handleVideoApproved(_ url: URL) {
        guard canUseAI else {
            showPaywall = true
            return
        }
        // 不能静默 return：没有资料时用户点了会以为"按钮坏了"。
        let profile: UserProfile
        if let existing = profiles.first {
            profile = existing
        } else {
            let created = UserProfile()
            created.onboarded = true
            modelContext.insert(created)
            try? modelContext.save()
            profile = created
        }
        lastURL = url
        filmVM.processVideo(
            url: url,
            identityContext: identity,
            modelContext: modelContext,
            profile: profile,
            isPro: purchaseManager.isPro
        ) { result in
            if let result {
                dismiss()
                filmVM.activeResult = result
            }
        }
    }
}

struct CameraCaptureView: UIViewControllerRepresentable {
    let onFinish: (URL?) -> Void

    func makeUIViewController(context: Context) -> CameraCaptureViewController {
        let vc = CameraCaptureViewController()
        vc.onFinish = onFinish
        return vc
    }

    func updateUIViewController(_ uiViewController: CameraCaptureViewController, context: Context) {}
}

final class CameraCaptureViewController: UIViewController, AVCaptureFileOutputRecordingDelegate {
    var onFinish: (URL?) -> Void
    private let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var isSessionConfigured = false

    init(onFinish: @escaping (URL?) -> Void = { _ in }) {
        self.onFinish = onFinish
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        self.onFinish = { _ in }
        super.init(coder: coder)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        addUI()
        requestPermissionsThenSetup()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard isSessionConfigured, !session.isRunning else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self, self.isSessionConfigured, !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        session.stopRunning()
    }

    /// Camera/mic permission must be granted BEFORE touching AVCaptureDeviceInput —
    /// on a fresh install (notDetermined) input creation fails, and any early-return
    /// without commitConfiguration leaves the session unbalanced so startRunning throws.
    private func requestPermissionsThenSetup() {
        let finish: (URL?) -> Void = { [weak self] url in
            // Async: the caller mutates SwiftUI presentation state; a synchronous call
            // from viewDidLoad would mutate it mid-view-update.
            DispatchQueue.main.async { self?.onFinish(url) }
        }
        AVCaptureDevice.requestAccess(for: .video) { [weak self] videoGranted in
            guard let self else { return }
            guard videoGranted else { finish(nil); return }
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                DispatchQueue.main.async { self?.setupSession(finish: finish) }
            }
        }
    }

    private func setupSession(finish: @escaping (URL?) -> Void) {
        session.beginConfiguration()
        session.sessionPreset = .high
        var configured = false
        do {
            guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                throw NSError(domain: "TakedownIQ.Camera", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "No back camera available"])
            }
            let input = try AVCaptureDeviceInput(device: camera)
            guard session.canAddInput(input) else {
                throw NSError(domain: "TakedownIQ.Camera", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "Cannot add camera input"])
            }
            session.addInput(input)
            if let mic = AVCaptureDevice.default(for: .audio),
               let micInput = try? AVCaptureDeviceInput(device: mic),
               session.canAddInput(micInput) {
                session.addInput(micInput)
            }
            guard session.canAddOutput(output) else {
                throw NSError(domain: "TakedownIQ.Camera", code: 3,
                              userInfo: [NSLocalizedDescriptionKey: "Cannot add movie output"])
            }
            session.addOutput(output)
            configured = true
        } catch {
            // Balanced commit below; then surface the failure to the caller.
        }
        // ALWAYS balance beginConfiguration, on every path.
        session.commitConfiguration()

        if configured {
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            layer.frame = view.bounds
            view.layer.addSublayer(layer)
            // addUI() ran before setup, so keep the controls above the preview layer.
            view.subviews.forEach { view.bringSubviewToFront($0) }
            previewLayer = layer
            isSessionConfigured = true
        } else {
            finish(nil)
        }
    }

    private func addUI() {
        let recordButton = UIButton(type: .system)
        recordButton.setTitle("  REC", for: .normal)
        recordButton.setTitleColor(.red, for: .normal)
        recordButton.titleLabel?.font = .boldSystemFont(ofSize: 22)
        recordButton.backgroundColor = UIColor.white.withAlphaComponent(0.15)
        recordButton.layer.cornerRadius = 36
        recordButton.accessibilityLabel = "Record match video"
        recordButton.addAction(UIAction { [weak self] _ in self?.toggleRecording(recordButton) }, for: .touchUpInside)
        recordButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(recordButton)
        NSLayoutConstraint.activate([
            recordButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            recordButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
            recordButton.widthAnchor.constraint(equalToConstant: 72),
            recordButton.heightAnchor.constraint(equalToConstant: 72)
        ])

        let banner = UILabel()
        banner.text = "Phone low (hip height) · landscape · whole body in frame"
        banner.textColor = .white
        banner.font = .systemFont(ofSize: 13, weight: .medium)
        banner.textAlignment = .center
        banner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(banner)
        NSLayoutConstraint.activate([
            banner.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            banner.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])
    }

    private func toggleRecording(_ button: UIButton) {
        if output.isRecording {
            output.stopRecording()
        } else {
            output.maxRecordedDuration = CMTime(seconds: 180, preferredTimescale: 600)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("capture-\(UUID().uuidString).mov")
            output.startRecording(to: url, recordingDelegate: self)
            button.setTitle("  STOP", for: .normal)
            button.setTitleColor(.white, for: .normal)
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        onFinish(error == nil ? outputFileURL : nil)
    }
}
