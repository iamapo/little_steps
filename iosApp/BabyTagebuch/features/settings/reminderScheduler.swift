import Shared
import UserNotifications

/// Mirrors the reminder list computed in Kotlin into pending local notifications.
enum ReminderScheduler {
    private static let prefix = "reminder-"

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func reschedule(state: SettingsUiState) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard let child = state.child, state.reminderSettings.isEnabled else {
            return
        }
        let settings = state.reminderSettings
        for occurrence in state.upcomingReminders {
            var components = Calendar.current.dateComponents([.year, .month, .day], from: Date(epochDay: occurrence.epochDay))
            components.hour = Int(settings.hour)
            components.minute = Int(settings.minute)
            let content = UNMutableNotificationContent()
            if occurrence.isMonthly {
                content.title = String(localized: "\(child.name) wird heute \(occurrence.number) Monate alt")
                content.body = String(localized: "Zeit für das Monatsfoto!")
            } else {
                content.title = String(localized: "\(child.name) ist heute \(occurrence.number) Wochen alt")
                content.body = String(localized: "Halte den Moment mit einem Foto fest.")
            }
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: "\(prefix)\(occurrence.epochDay)", content: content, trigger: trigger)
            try? await center.add(request)
        }
    }
}
