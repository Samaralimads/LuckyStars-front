//
//  ReminderScheduler.swift
//  LuckyStars
//
//  Reminders that appear on the phone itself (no server involved):
//   - the day before a planned date, at 9:00
//   - before the anniversary and the important dates, as many days before as the user chose
//
//  `refresh()` looks at the current data and replaces every scheduled reminder, so it is safe to call
//  whenever something changes (and each time the app opens, which also rolls yearly dates forward).
//

import Foundation
import UserNotifications

enum ReminderScheduler {
    private static let reminderHour = 9
    /// iOS keeps at most 64 pending notifications per app.
    private static let maxRequests = 60

    struct Reminder {
        let id: String
        let fireDate: Date
        let title: String
        let body: String
    }

    // MARK: - Permission
    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    // MARK: - Refresh
    /// - Parameter askIfNeeded: ask for permission (once, by iOS's own rules) if there is something to remind about.
    static func refresh(askIfNeeded: Bool = false) async {
        guard NotificationPreferences.upcomingActivities || NotificationPreferences.specialDates else {
            cancelAll()
            return
        }

        async let planned = try? PlannedActivityService.getCoupleActivities()
        async let importantDates = try? ProfileService.fetchImportantDates()
        async let couple = try? ProfileService.fetchCouple()
        let (plannedResult, datesResult, coupleResult) = await (planned, importantDates, couple)

        // Offline or signed out: keep whatever is already scheduled.
        guard plannedResult != nil || datesResult != nil || coupleResult != nil else { return }

        let reminders = buildReminders(
            planned: plannedResult ?? [],
            importantDates: datesResult ?? [],
            couple: coupleResult
        )

        var status = await authorizationStatus()
        if status == .notDetermined {
            guard askIfNeeded, !reminders.isEmpty, await requestPermission() else { return }
            status = await authorizationStatus()
        }
        guard status == .authorized || status == .provisional || status == .ephemeral else {
            cancelAll()
            return
        }

        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        let calendar = Calendar.current
        for reminder in reminders.prefix(maxRequests) {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
        }
    }

    #if DEBUG
    /// For testing only (not in the App Store build): a reminder in 5 seconds.
    /// Leave the app (Home screen) right after tapping, because iOS doesn't show banners while the app is open.
    static func sendTest() async {
        await requestPermission()
        guard await authorizationStatus() == .authorized else { return }
        let content = UNMutableNotificationContent()
        content.title = "Your date is tomorrow"
        content.body = "Pottery Workshop at 18:30"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "luckystars.test", content: content, trigger: trigger)
        )
    }
    #endif

    // MARK: - What to remind about
    private static func buildReminders(
        planned: [PlannedActivity],
        importantDates: [ProfileService.ImportantDateResponse],
        couple: Couple?
    ) -> [Reminder] {
        let now = Date.now
        let calendar = Calendar.current
        var reminders: [Reminder] = []

        // Planned dates: the day before, at 9:00.
        if NotificationPreferences.upcomingActivities {
            for item in planned where item.isAccepted {
                guard let date = item.parsedDate, date > now,
                      let fire = fireDate(for: date, daysBefore: 1, calendar: calendar), fire > now
                else { continue }

                reminders.append(Reminder(
                    id: "luckystars.planned.\(item.id.uuidString)",
                    fireDate: fire,
                    title: "Your date is tomorrow",
                    body: "\(item.activityTitle) at \(date.formatted(date: .omitted, time: .shortened))"
                ))
            }
        }

        if NotificationPreferences.specialDates {
            // Important dates with a reminder.
            for item in importantDates where item.reminderEnabled == true {
                guard let day = APIDate.day(from: item.date) else { continue }
                let daysBefore = max(item.reminderDaysBefore ?? 0, 0)
                let occurrence = (item.repeatYearly ?? false)
                    ? nextOccurrence(of: day, from: now, calendar: calendar)
                    : day
                guard let occurrence,
                      let fire = fireDate(for: occurrence, daysBefore: daysBefore, calendar: calendar), fire > now
                else { continue }

                reminders.append(Reminder(
                    id: "luckystars.important.\(item.id.uuidString)",
                    fireDate: fire,
                    title: item.label,
                    body: daysText(daysBefore)
                ))
            }

            // The anniversary.
            if let daysBefore = AnniversaryReminderStore.load(),
               let start = couple.flatMap({ APIDate.day(from: $0.relationshipStartDate) }),
               let occurrence = nextOccurrence(of: start, from: now, calendar: calendar),
               let fire = fireDate(for: occurrence, daysBefore: daysBefore, calendar: calendar), fire > now {
                let years = calendar.component(.year, from: occurrence) - calendar.component(.year, from: start)
                let together = years > 0 ? " · \(years) \(years == 1 ? "year" : "years") together" : ""
                reminders.append(Reminder(
                    id: "luckystars.anniversary",
                    fireDate: fire,
                    title: "Your anniversary is coming up",
                    body: daysText(daysBefore) + together
                ))
            }
        }

        return reminders.sorted { $0.fireDate < $1.fireDate }
    }

    // MARK: - Dates
    /// 9:00 on the day that is `daysBefore` days before `occurrence`.
    private static func fireDate(for occurrence: Date, daysBefore: Int, calendar: Calendar) -> Date? {
        guard let day = calendar.date(byAdding: .day, value: -daysBefore, to: calendar.startOfDay(for: occurrence)) else {
            return nil
        }
        return calendar.date(bySettingHour: reminderHour, minute: 0, second: 0, of: day)
    }

    /// The next time this month and day comes round (today counts). Handles 29 February.
    static func nextOccurrence(of day: Date, from now: Date, calendar: Calendar) -> Date? {
        let components = calendar.dateComponents([.month, .day], from: day)
        return calendar.nextDate(
            after: calendar.startOfDay(for: now).addingTimeInterval(-1),
            matching: components,
            matchingPolicy: .nextTime
        )
    }

    static func daysText(_ days: Int) -> String {
        switch days {
        case 0: return "Today"
        case 1: return "Tomorrow"
        default: return "In \(days) days"
        }
    }
}
