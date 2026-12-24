import Foundation
import UserNotifications

/// Erinnert abends ans Schlafengehen. Die Zeit ist jeden Tag etwas anders, deshalb ist jeder Abend einzeln eingetragen.
enum BedtimeNotice {
    /// Bei jedem Eintragen die gleichen Kennungen, deshalb gibt es nie zwei für denselben Abend
    private static let ids = (0..<7).map { "bedtime-\($0)" }

    /// Beim Öffnen hat sie ihren Zweck erfüllt
    static func clear() { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids) }

    static func schedule(_ d: AppData, now: Date = Date()) {
        let n = UNUserNotificationCenter.current()
        n.removePendingNotificationRequests(withIdentifiers: ids)
        // Eine schon zugestellte bleibt liegen: Auch mitten am Abend kommen im Hintergrund noch Werte an, und dann wird neu eingetragen
        guard d.settings.bedtime == true else { clear(); return }
        for (id, c) in zip(ids, Bedtime.calls(d, now: now)) {
            let text = UNMutableNotificationContent()
            text.title = c.title
            text.body = c.text
            text.sound = .default
            let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: c.at)
            n.add(UNNotificationRequest(identifier: id, content: text, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
        }
    }
}
