//
//  NotificationPreferences.swift
//  LuckyStars
//
//  The three switches in Settings > Notification Settings, kept on this phone.
//

import Foundation

enum NotificationPreferences {
    private static let partnerKey = "notifications.partnerResponse"
    private static let upcomingKey = "notifications.upcomingActivities"
    private static let specialKey = "notifications.specialDates"
    private static let feedOpenedKey = "notifications.feedLastOpened"
    private static let clearedKey = "notifications.clearedFeedItems"

    /// Show the partner's proposals and replies in the notifications list.
    static var partnerResponse: Bool {
        get { value(partnerKey) }
        set { UserDefaults.standard.set(newValue, forKey: partnerKey) }
    }

    /// Remind about upcoming planned dates.
    static var upcomingActivities: Bool {
        get { value(upcomingKey) }
        set { UserDefaults.standard.set(newValue, forKey: upcomingKey) }
    }

    /// Remind about the anniversary and the important dates.
    static var specialDates: Bool {
        get { value(specialKey) }
        set { UserDefaults.standard.set(newValue, forKey: specialKey) }
    }

    /// When the notifications list was last opened: anything newer is marked as new.
    static var feedLastOpened: Date? {
        get { UserDefaults.standard.object(forKey: feedOpenedKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: feedOpenedKey) }
    }

    /// Rows of the notifications list the user cleared. Phone only: nothing is sent to the server.
    static var clearedFeedItems: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: clearedKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: clearedKey) }
    }

    /// Everything on by default.
    private static func value(_ key: String) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }

    static func clear() {
        [partnerKey, upcomingKey, specialKey, feedOpenedKey, clearedKey].forEach {
            UserDefaults.standard.removeObject(forKey: $0)
        }
    }
}
