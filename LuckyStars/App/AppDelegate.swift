//
//  AppDelegate.swift
//  LuckyStars
//
//  The parts of push notifications that iOS only reports to an app delegate.
//

import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Set by LuckyStarsApp, so a tapped notification can open the right screen.
    weak var appState: AppState?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // Apple gave this phone its push address.
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushRegistration.didReceive(token: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        print("Couldn't register for push notifications: \(error)")
    }

    // A notification arrives while the app is open: no banner (you are already looking at the app), but the
    // icon number updates and what is on screen reloads, so the news just appears.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        appState?.coupleChanged()
        return [.badge]
    }

    // The user tapped a notification: proposals, replies and "joined you" all land on the dashboard.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        appState?.requestedTab = .dashboard
    }
}
