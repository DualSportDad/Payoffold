import Foundation
import UserNotifications

enum NotificationHelper {
    static func scheduleReminder(for entry: ScheduleEntry, minutesBefore: Int) {
        let content = UNMutableNotificationContent()
        content.title = entry.title
        content.body = "Upcoming shift reminder"
        let fireDate = entry.date.addingTimeInterval(TimeInterval(-minutesBefore * 60))
        guard fireDate > Date() else { return }
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let req = UNNotificationRequest(identifier: entry.id.uuidString, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(req)
    }
    
    static func cancelReminder(for id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }
}
