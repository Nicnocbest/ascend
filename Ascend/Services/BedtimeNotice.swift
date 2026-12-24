import Foundation
import UserNotifications

/// Erinnert abends ans Schlafengehen. Die Zeit ist jeden Tag etwas anders, deshalb ist jeder Abend einzeln eingetragen.
enum BedtimeNotice {
    /// Bei jedem Eintragen die gleichen Kennungen, deshalb gibt es nie zwei für denselben Abend
    private static let ids = (0..<7).map { "bedtime-\($0)" }

    static func schedule(_ d: AppData, now: Date = Date()) {
        let n = UNUserNotificationCenter.current()
        n.removePendingNotificationRequests(withIdentifiers: ids)
        n.removeDeliveredNotifications(withIdentifiers: ids)
        guard d.settings.bedtime == true else { return }
        for (id, c) in zip(ids, Bedtime.calls(d, now: now)) {
            let text = UNMutableNotificationContent()
            text.title = c.title
            text.body = c.text
            text.sound = .default
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: c.at)
            n.add(UNNotificationRequest(identifier: id, content: text, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }

    /// Angetippt: Die Schlafseite geht auf
    @MainActor
    static func tapped(_ id: String) {
        if id.hasPrefix("bedtime") { Way.shared.open = .sleep }
    }
}
