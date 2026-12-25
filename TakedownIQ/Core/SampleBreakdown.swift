import Foundation

/// 内置示例拆解：不写入 SwiftData、不计入统计，只用于让新用户在没有比赛视频时也能看到完整价值。
struct DemoEvent: Identifiable {
    let id = UUID()
    let t: Double
    let kind: EventKind
    let title: String
    let whereText: String
    let whyText: String
    let drillID: String
    let confidence: Double
}

struct DemoBreakdown {
    let duration: Double
    let summary: String
    let events: [DemoEvent]

    static let sample = DemoBreakdown(
        duration: 125,
        summary: "You won the hand fight early, then gave up two takedowns by dropping your hips after their first fake. Biggest fix: keep your hips under you and re-attack the moment their shot stops.",
        events: [
            DemoEvent(
                t: 18.4,
                kind: .mistake,
                title: "Hips high after their fake",
                whereText: "hips above shoulders, chest over knees",
                whyText: "You bit on the fake and stood up, so their second shot came in under your hips.",
                drillID: "penetration-step",
                confidence: 0.86
            ),
            DemoEvent(
                t: 42.1,
                kind: .chance,
                title: "Re-shot window missed",
                whereText: "their shot stopped at your lead thigh",
                whyText: "You cleared the shot but stayed planted instead of attacking the space behind them.",
                drillID: "re-attack",
                confidence: 0.79
            ),
            DemoEvent(
                t: 73.5,
                kind: .good,
                title: "Sprawl before circling",
                whereText: "hips on the mat, chest high",
                whyText: "You sprawled first and circled second — exactly the order that kills a shot.",
                drillID: "sprawl",
                confidence: 0.91
            ),
            DemoEvent(
                t: 96.2,
                kind: .mistake,
                title: "Flat on bottom, no base",
                whereText: "chest down, elbows narrow",
                whyText: "You went flat before building your base, so their ride never had to work.",
                drillID: "stand-up",
                confidence: 0.84
            )
        ]
    )
}
