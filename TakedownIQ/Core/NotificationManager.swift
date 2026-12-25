import Foundation
import UserNotifications

/// 本地通知：每日训练提醒 + 每周称重提醒。全部为本地调度，不涉及推送服务器。
final class NotificationManager: ObservableObject {
    static let shared = NotificationManager()

    static let dailyDrillID = "tdiq.daily.drill"
    static let weeklyWeighInID = "tdiq.weekly.weighin"

    @Published var authorized = false

    private let center = UNUserNotificationCenter.current()

    func refreshAuthorization() async {
        let settings = await center.notificationSettings()
        let granted = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        await MainActor.run { authorized = granted }
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
            await MainActor.run { authorized = granted }
            return granted
        } catch {
            return false
        }
    }

    func applyDailyDrill(enabled: Bool, hour: Int, minute: Int) async {
        center.removePendingNotificationRequests(withIdentifiers: [Self.dailyDrillID])
        guard enabled else { return }
        guard await ensureAuthorized() else { return }

        let content = UNMutableNotificationContent()
        content.title = "Today's mat work is waiting"
        content.body = "15 minutes of drills. Your streak and your next match will thank you."
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: Self.dailyDrillID, content: content, trigger: trigger))
    }

    func applyWeeklyWeighIn(enabled: Bool, weekday: Int, hour: Int, minute: Int) async {
        center.removePendingNotificationRequests(withIdentifiers: [Self.weeklyWeighInID])
        guard enabled else { return }
        guard await ensureAuthorized() else { return }

        let content = UNMutableNotificationContent()
        content.title = "Weigh-in check"
        content.body = "Log today's weight so Safe Cut can keep you inside the 1% per week curve."
        content.sound = .default

        var components = DateComponents()
        components.weekday = weekday
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: Self.weeklyWeighInID, content: content, trigger: trigger))
    }

    func pendingIdentifiers() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }

    private func ensureAuthorized() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            await MainActor.run { authorized = true }
            return true
        case .notDetermined:
            return await requestAuthorization()
        default:
            await MainActor.run { authorized = false }
            return false
        }
    }
}
