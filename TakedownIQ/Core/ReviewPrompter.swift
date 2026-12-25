import Foundation
import StoreKit
import UIKit

/// 评分引导：只在正向动作累计 2 次后请求一次，每个版本最多一次，避免骚扰。
enum ReviewPrompter {
    private static let promptedVersionKey = "review.prompted.version"
    private static let positiveActionsKey = "review.positive.actions"

    @MainActor
    static func recordPositiveAction() {
        let defaults = UserDefaults.standard
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        guard defaults.string(forKey: promptedVersionKey) != version else { return }

        let actions = defaults.integer(forKey: positiveActionsKey) + 1
        defaults.set(actions, forKey: positiveActionsKey)
        guard actions >= 2 else { return }

        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }

        defaults.set(version, forKey: promptedVersionKey)
        AppStore.requestReview(in: scene)
    }
}
