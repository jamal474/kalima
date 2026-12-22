import Foundation
import UserNotifications

/// Reads when this install stops launching. With a free Apple account the
/// provisioning profile embedded in the app expires 7 days after it was made.
enum SigningStatus {

    /// nil in the simulator (no embedded profile).
    static let expirationDate: Date? = EmbeddedProfile.expirationDate

    /// The app that installed this copy, or nil when it came from Xcode or iloader.
    /// SideStore and AltStore each register a URL scheme in the apps they sign.
    static let storeName: String? = {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        if schemes.contains(where: { $0.hasPrefix("sidestore-") }) { return "SideStore" }
        if schemes.contains(where: { $0.hasPrefix("altstore-") }) { return "AltStore" }
        return nil
    }()

    /// How to renew this copy, in one sentence.
    static var renewHint: String {
        switch storeName {
        case "SideStore": return "Turn on the VPN you use with SideStore, open SideStore and tap Refresh All."
        case "AltStore": return "Open AltStore on the same Wi-Fi as AltServer and tap Refresh All."
        default: return "Reinstall it over this copy with Xcode or iloader. If your Mac refreshes it automatically, keep the Mac awake on the same Wi-Fi."
        }
    }

    static var timeLeft: TimeInterval? {
        expirationDate.map { $0.timeIntervalSinceNow }
    }

    /// Show a warning on the dashboard when less than two days are left.
    static var isExpiringSoon: Bool {
        guard let left = timeLeft else { return false }
        return left < 2 * 86_400
    }

    private static let reminderIDs = ["kalima.signing.24h", "kalima.signing.3h"]

    /// Schedules local notifications 24 h and 3 h before expiry (local
    /// notifications need no paid account). Re-run on every launch: a refresh
    /// installs a new profile, so old reminders are replaced.
    static func scheduleExpiryReminders() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: reminderIDs)
        guard UserDefaults.standard.object(forKey: StudySettings.Key.expiryReminder) as? Bool ?? true,
              let expiry = expirationDate, expiry > Date() else { return }

        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }

        let formatter = DateFormatter()
        formatter.dateFormat = "EEE h:mm a"
        let when = formatter.string(from: expiry)

        for (id, hoursBefore) in zip(reminderIDs, [24.0, 3.0]) {
            let fireDate = expiry.addingTimeInterval(-hoursBefore * 3600)
            guard fireDate > Date() else { continue }
            let content = UNMutableNotificationContent()
            content.title = "kalima needs a refresh"
            content.body = "The free signing runs out \(when). \(renewHint)"
            content.sound = .default
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }
}
