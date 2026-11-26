//
//  PushRegistration.swift
//  LuckyStars
//
//  Push notifications, app side: ask permission, get this phone's address from Apple, send it to the
//  server, and take it back at logout. The server does the sending.
//

import UIKit
import UserNotifications

enum PushRegistration {
    private static let tokenKey = "push.deviceToken"

    /// "sandbox" for builds run from Xcode, "production" for TestFlight and the App Store.
    static var environment: String {
        #if DEBUG
        "sandbox"
        #else
        "production"
        #endif
    }

    /// This phone's push address, as Apple last gave it.
    static var token: String? {
        get { UserDefaults.standard.string(forKey: tokenKey) }
        set { UserDefaults.standard.set(newValue, forKey: tokenKey) }
    }

    /// Asks permission the first time (banner, sound and the number on the icon), then asks Apple for
    /// this phone's address. Apple answers through AppDelegate, which calls `didReceive`.
    static func start(askIfNeeded: Bool) async {
        var status = await ReminderScheduler.authorizationStatus()
        if status == .notDetermined {
            guard askIfNeeded, await ReminderScheduler.requestPermission() else { return }
            status = await ReminderScheduler.authorizationStatus()
        }
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }
        UIApplication.shared.registerForRemoteNotifications()
    }

    /// Apple gave this phone its address.
    static func didReceive(token data: Data) {
        token = data.map { String(format: "%02x", $0) }.joined()
        Task { await sync() }
    }

    /// Sends the address to the server for the signed-in user. Safe to call as often as you like.
    static func sync() async {
        guard JWTService.hasUsableToken(), let token else { return }
        do {
            try await DeviceService.register(token: token, environment: environment)
        } catch {
            if !error.isCancellation { print("Push registration error: \(error)") }
        }
    }

    /// At logout: the next person on this phone must not get this account's notifications.
    static func stop(bearerToken: String?) {
        guard let token, let bearerToken else { return }
        Task { await DeviceService.unregister(token: token, bearerToken: bearerToken) }
    }

    /// The number on the app icon.
    static func setBadge(_ count: Int) {
        Task { try? await UNUserNotificationCenter.current().setBadgeCount(count) }
    }
}
