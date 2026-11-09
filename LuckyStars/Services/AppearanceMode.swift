//
//  AppearanceMode.swift
//  LuckyStars
//
//  The Light / Dark / System choice from Settings. It describes the phone, not the account,
//  so it is kept on the phone and survives logging out.
//

import SwiftUI

enum AppearanceMode: String, CaseIterable, Identifiable {
    /// Follows the phone's own setting (the default).
    case system
    case light
    case dark

    static let storageKey = "appearanceMode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light:  "Light"
        case .dark:   "Dark"
        }
    }

    /// nil lets the phone decide.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light:  .light
        case .dark:   .dark
        }
    }
}
