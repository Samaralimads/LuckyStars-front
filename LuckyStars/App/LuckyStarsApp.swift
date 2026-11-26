//
//  LuckyStarsApp.swift
//  LuckyStars
//
//  Created by Samara Lima da Silva on 09/02/2026.
//

import SwiftUI

@main
struct LuckyStarsApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()
    @AppStorage(AppearanceMode.storageKey) private var appearance = AppearanceMode.system

    var body: some Scene {
        WindowGroup {
            Group {
            if !appState.isAuthenticated {
                NavigationStack {
                    WelcomeView()
                }
                .environment(appState)
            } else if appState.isOnboarding {
                NavigationStack {
                    AddCodePairingView()
                }
                .environment(appState)
            } else {
                NavigationStack {
                    TabBar()
                }
                .environment(appState)
            }
            }
            // nil follows the phone; Light / Dark come from the Appearance row in Settings.
            .preferredColorScheme(appearance.colorScheme)
            .onAppear { appDelegate.appState = appState }
        }
    }
}
