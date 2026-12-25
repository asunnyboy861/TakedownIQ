import Foundation

/// 最近一次云端 AI 调用的结果，仅保存在本机内存，用于 Me → Diagnostics 给客服看。
/// 不上传、不落盘、不包含影片内容或 JWS 全文。
@MainActor
final class AIDiagnostics: ObservableObject {
    static let shared = AIDiagnostics()

    @Published private(set) var lastStatus: Int?
    @Published private(set) var lastDetail: String?
    @Published private(set) var lastStage: String?
    @Published private(set) var lastAt: Date?
    @Published private(set) var didSucceed = false

    func record(status: Int?, detail: String?, stage: String) {
        lastStatus = status
        lastDetail = detail
        lastStage = stage
        lastAt = Date()
        didSucceed = status == 200
    }

    func reset() {
        lastStatus = nil
        lastDetail = nil
        lastStage = nil
        lastAt = nil
        didSucceed = false
    }

    var statusLine: String {
        guard let lastStatus else { return "No cloud request yet" }
        let detail = lastDetail.map { " · \($0)" } ?? ""
        let at = lastAt.map { " · \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""
        return "HTTP \(lastStatus)\(detail)\(at)"
    }
}
