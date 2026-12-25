import Foundation

struct FrameShot: Identifiable, Sendable {
    let id: UUID
    let t: Double
    let jpegData: Data
}

struct EventObservationDraft: Sendable {
    var t: Double
    var kind: EventKind
    var title: String
    var whereText: String
    var whyText: String
    var drillID: String
    var confidence: Double
    var unclear: Bool
}

struct BreakdownAggregate: Sendable {
    var observations: [EventObservationDraft]
    var summary: String
    var topDrills: [String]
}

enum AIError: Error, LocalizedError {
    case upstream, empty, invalidResponse
    case rateLimited
    /// 本机没有有效购买 → 引导购买（只有这种情况才允许出现付款字样）。
    case purchaseRequired
    /// 本机有有效购买，但服务端没认这张凭证 → 引导"恢复购买/联系客服"，绝不提示再买。
    case entitlementNotConfirmed
    case offline
    case consentRequired

    var errorDescription: String? {
        switch self {
        case .upstream, .invalidResponse:
            return "The AI coach hiccuped on that request. Nothing was used — tap RETRY."
        case .empty:
            return "The AI coach returned nothing usable. Nothing was used — tap RETRY."
        case .rateLimited:
            return "That's a lot of film in one hour. Give it a couple of minutes, then tap RETRY."
        case .purchaseRequired:
            return "AI film breakdown is part of Pro. Unlock the Season Pass, or watch the free sample breakdown first."
        case .entitlementNotConfirmed:
            return "We couldn't confirm your purchase with the AI service. Tap RESTORE PURCHASES — if it still fails, send us a note from Me → Contact Support and we'll fix it."
        case .offline:
            return "You look offline. Connect to the internet and tap RETRY — nothing was used."
        case .consentRequired:
            return "AI film analysis is off. Open Me > AI & Data Sharing to allow your film to be sent."
        }
    }

    /// 是否需要把用户送到"购买"入口（付费用户永远不该为 true）。
    var requiresPurchase: Bool { self == .purchaseRequired }
    /// 是否需要把用户送到"恢复购买"入口。
    var requiresRestore: Bool { self == .entitlementNotConfirmed }
}

enum GLMConfig {
    static let primaryURL = URL(string: "https://cramjam-api.calcs.top")!
    static let fallbackURL = URL(string: "https://cramjam-proxy.iocompile67692.workers.dev")!
    static let model = "glm-5.3-flash"
    // 必须与 Worker D1 `apps` 白名单注册的 appId 完全一致（验签会做 appId↔bundleId 绑定校验）
    static let appId = "takedown-iq"
    /// 测试通道 devKey：从 bundle 资源 GLMProxySecret.txt 读取（该文件已 .gitignore，不随生产包分发）。
    /// 生产包不含此文件且无有效购买凭证时 → purchaseRequired（引导购买，而不是"验签失败"）。
    static var devKey: String? {
        guard let url = Bundle.main.url(forResource: "GLMProxySecret", withExtension: "txt"),
              let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return key.isEmpty ? nil : key
    }
}

actor GLMClient {
    static let shared = GLMClient()
    private var activeURL: URL = GLMConfig.primaryURL

    /// 当前有效购买凭证（StoreKit 2 JWS）。与界面上的 Pro 判定同源：
    /// PurchaseManager 认为"有效"的那一条交易，就是这里发出去的那一条。
    private static func currentEntitlementJWS() async -> String? {
        await MainActor.run { PurchaseManager.shared.entitlementJWS }
    }

    func runBreakdown(
        frames: [FrameShot],
        profile: UserProfile,
        identityContext: String,
        onProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws -> BreakdownAggregate {
        var all: [EventObservationDraft] = []
        let batches = stride(from: 0, to: frames.count, by: 6).map { Array(frames[$0..<min($0 + 6, frames.count)]) }
        let totalSteps = batches.count + 1 // +1 = 最后的总评
        var step = 0
        for batch in batches {
            if Task.isCancelled { throw CancellationError() }
            step += 1
            onProgress?(step, totalSteps)
            let observations = try await analyze(batch: batch, profile: profile, identityContext: identityContext)
            all.append(contentsOf: observations)
        }
        step += 1
        onProgress?(step, totalSteps)
        let summary = try await aggregate(observations: all, frames: frames, profile: profile)
        let topDrills = Dictionary(grouping: all, by: { $0.drillID })
            .sorted { $0.value.count > $1.value.count }
            .prefix(3)
            .map(\.key)
        return BreakdownAggregate(observations: all, summary: summary, topDrills: topDrills)
    }

    private func send(payload: [String: Any]) async throws -> Data {
        // 硬门禁：没有用户明确授权，任何帧/资料都不得离开设备。
        guard AIConsent.isGranted else { throw AIError.consentRequired }

        var body: [String: Any] = [
            "appId": GLMConfig.appId,
            "userId": AppState.deviceID,
            "payload": payload
        ]
        // 通道：购买凭证 JWS（生产）→ devKey（开发期，文件不随生产包分发）→ 无凭证 = 确实没买。
        let hasEntitlement: Bool
        if let jws = await Self.currentEntitlementJWS() {
            body["appTransaction"] = jws
            hasEntitlement = true
        } else if let devKey = GLMConfig.devKey {
            body["devKey"] = devKey
            hasEntitlement = false
        } else {
            throw AIError.purchaseRequired
        }

        var request = URLRequest(url: activeURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let urlError as URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                throw AIError.offline
            default:
                throw AIError.upstream
            }
        }

        guard let http = response as? HTTPURLResponse else { throw AIError.invalidResponse }
        let detail = Self.serverDetail(from: data)
        await AIDiagnostics.shared.record(status: http.statusCode, detail: detail, stage: "breakdown")

        switch http.statusCode {
        case 200:
            return data
        case 401, 403:
            // 有凭证却被拒 = 服务端没认这张凭证（档位未开通/验签未通过），
            // 提示"恢复购买/联系客服"；没有凭证才是真的需要购买。
            throw hasEntitlement ? AIError.entitlementNotConfirmed : AIError.purchaseRequired
        case 429:
            throw AIError.rateLimited
        default:
            throw AIError.upstream
        }
    }

    /// Worker 在 401 时会带 `detail`（type_not_entitled / season_expired / chain_unrooted …），
    /// 只取错误码级别信息用于诊断，不含任何用户数据。
    private static func serverDetail(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return object["detail"] as? String ?? object["error"] as? String
    }

    private func complete(messages: [[String: Any]], maxTokens: Int) async throws -> String {
        let payload: [String: Any] = [
            "model": GLMConfig.model,
            "messages": messages,
            "thinking": ["level": "low"],
            "max_tokens": maxTokens,
            "response_format": ["type": "json_object"]
        ]
        do {
            return try await extractContent(from: try await send(payload: payload))
        } catch let error as AIError where error == .rateLimited || error.requiresPurchase
            || error.requiresRestore || error == .consentRequired || error == .offline {
            throw error // 限频/凭证/授权/离线：换线路无意义，直接抛给上层展示对应文案
        } catch {
            activeURL = (activeURL == GLMConfig.primaryURL) ? GLMConfig.fallbackURL : GLMConfig.primaryURL
            return try await extractContent(from: try await send(payload: payload))
        }
    }

    private func extractContent(from data: Data) throws -> String {
        struct Wrap: Decodable {
            struct Choice: Decodable {
                struct Msg: Decodable { let content: String? }
                let message: Msg
            }
            let choices: [Choice]
        }
        let wrap = try JSONDecoder().decode(Wrap.self, from: data)
        guard let content = wrap.choices.first?.message.content, !content.isEmpty else {
            throw AIError.empty
        }
        return content
    }

    private func analyze(batch: [FrameShot], profile: UserProfile, identityContext: String) async throws -> [EventObservationDraft] {
        let frameTimes = batch.enumerated()
            .map { "frame#\($0.offset) t=\(String(format: "%.1f", $0.element.t))s" }
            .joined(separator: ", ")
        let system = Self.analysisPrompt(profile: profile, frameTimes: frameTimes, identityContext: identityContext)
        var content: [[String: Any]] = [["type": "text", "text": "Analyze these wrestling frames in order and output the strict JSON."]]
        for frame in batch {
            content.append([
                "type": "image_url",
                "image_url": ["url": "data:image/jpeg;base64,\(frame.jpegData.base64EncodedString())"]
            ])
        }
        let messages: [[String: Any]] = [
            ["role": "system", "content": system],
            ["role": "user", "content": content]
        ]
        let raw = try await complete(messages: messages, maxTokens: 8192)
        return ResponseValidator.validate(raw: raw, frames: batch)
    }

    private func aggregate(observations: [EventObservationDraft], frames: [FrameShot], profile: UserProfile) async throws -> String {
        let listing = observations.map { obs in
            "t=\(String(format: "%.1f", obs.t)) [\(obs.kind.rawValue)] \(obs.title): where \(obs.whereText); why \(obs.whyText)"
        }.joined(separator: "\n")
        let system = """
        You are Coach TD, an elite American wrestling coach. You are given timestamped observations from one wrestler's match film. Write the match summary: 2 sentences max (<=30 words each), direct and specific, folkstyle terms only. Then name the single biggest fix. Never mention weight cutting. Output strict JSON: {"summary":"...","biggest_fix":"..."}
        """
        let messages: [[String: Any]] = [
            ["role": "system", "content": system],
            ["role": "user", "content": "Wrestler: \(profile.levelRaw), focus \(profile.positionRaw).\nObservations:\n\(listing.isEmpty ? "No technique-relevant observations — frames were unclear." : listing)"]
        ]
        let raw = try await complete(messages: messages, maxTokens: 4096)
        struct Agg: Decodable { let summary: String }
        if let data = raw.data(using: .utf8),
           let agg = try? JSONDecoder().decode(Agg.self, from: data) {
            return agg.summary
        }
        return raw
    }

    private static func analysisPrompt(profile: UserProfile, frameTimes: String, identityContext: String) -> String {
        """
        You are Coach TD, an elite American wrestling coach analyzing film for a \(profile.levelRaw) wrestler (focus: \(profile.positionRaw), folkstyle). \(identityContext.isEmpty ? "" : "The wrestler says: \(identityContext).")
        Frames provided IN ORDER: \(frameTimes).
        For EVERY frame decide: is there a technique-relevant observation?
        Output STRICT JSON only, no other text:
        {"observations":[{"frame_index":1,"t":12.4,"kind":"mistake|good|chance","title":"<=8 words","where":"<=12 words body part or position","why":"<=20 words cause","drill_id":"one of: stance-motion, penetration-step, level-change, sprawl, front-headlock, stand-up, sit-out, hip-heist, half-defense, tilt, cradle, arm-bar, ankle-hold, escape-roll, re-attack, hand-fighting, pummeling, close-distance, off-balance, snap-down, fake-shot, high-crotch, double-leg, single-leg, fireman, knee-tap, chain-wrestling, mat-return, breakdown, ride-legs, tilt-turn, pin-combo, conditioning, footwork, posture","confidence":0.0,"unclear":false}],"summary":"<=30 words","top_drills":["drill_id","drill_id","drill_id"]}
        Rules: every t must exactly equal one of the given frame times. If a frame is ambiguous (facing away, cut off, motion blur) set unclear=true and confidence<=0.5. Never invent takedowns you cannot see. Wrestling terms only (setups, level change, penetration step, sprawl, stand-up, sit-out, tilt, cradle). Never give weight cutting, dehydration, or sauna advice.
        """
    }
}

enum ResponseValidator {
    static func validate(raw: String, frames: [FrameShot]) -> [EventObservationDraft] {
        struct Obs: Decodable {
            let frame_index: Int?
            let t: Double?
            let kind: String?
            let title: String?
            let where_: String?
            let why: String?
            let drill_id: String?
            let confidence: Double?
            let unclear: Bool?
            enum CodingKeys: String, CodingKey {
                case frame_index, t, kind, title
                case where_ = "where"
                case why, drill_id, confidence, unclear
            }
        }
        struct Root: Decodable { let observations: [Obs]? }
        guard let start = raw.firstIndex(of: "{"), let end = raw.lastIndex(of: "}") else { return [] }
        let jsonText = String(raw[start...end])
        guard let data = jsonText.data(using: .utf8),
              let root = try? JSONDecoder().decode(Root.self, from: data) else { return [] }
        let validTimes = Set(frames.map { ($0.t * 10).rounded() })
        return (root.observations ?? []).compactMap { o in
            guard let t = o.t, validTimes.contains((t * 10).rounded()) else { return nil }
            guard let kindRaw = o.kind, let kind = EventKind(rawValue: kindRaw) else { return nil }
            let title = o.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !title.isEmpty else { return nil }
            return EventObservationDraft(
                t: t,
                kind: kind,
                title: title,
                whereText: o.where_ ?? "",
                whyText: o.why ?? "",
                drillID: o.drill_id ?? "stance-motion",
                confidence: min(max(o.confidence ?? 0, 0), 1),
                unclear: o.unclear ?? false
            )
        }
    }
}
