import Foundation

/// 第三方 AI（Zhipu AI / Z.ai）数据共享的本地授权记录。
/// 只有用户在上传影片前明确点击“ALLOW”后，GLMClient 才允许发送任何帧或资料。
enum AIConsent {
    /// 隐私政策与披露文案的版本号：披露内容变更时递增，用户会被重新询问。
    static let version = "2026-10-22"

    private static let grantedKey = "ai.filmAnalysis.granted"
    private static let versionKey = "ai.filmAnalysis.version"
    private static let dateKey = "ai.filmAnalysis.grantedAt"

    static var isGranted: Bool {
        let defaults = UserDefaults.standard
        return defaults.bool(forKey: grantedKey)
            && defaults.string(forKey: versionKey) == version
    }

    static var grantedAt: Date? {
        let timestamp = UserDefaults.standard.double(forKey: dateKey)
        return timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil
    }

    static func grant() {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: grantedKey)
        defaults.set(version, forKey: versionKey)
        defaults.set(Date.now.timeIntervalSince1970, forKey: dateKey)
    }

    static func withdraw() {
        let defaults = UserDefaults.standard
        defaults.set(false, forKey: grantedKey)
        defaults.removeObject(forKey: versionKey)
        defaults.removeObject(forKey: dateKey)
    }
}
