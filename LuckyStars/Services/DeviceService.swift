//
//  DeviceService.swift
//  LuckyStars
//
//  Tells the server the push address of this phone, and takes it back at logout.
//

import Foundation

enum DeviceService {
    private struct RegisterBody: Encodable {
        let token: String
        let environment: String
    }

    static func register(token: String, environment: String) async throws {
        try await APIClient.shared.requestEmpty(
            "/devices",
            method: "PUT",
            body: RegisterBody(token: token, environment: environment)
        )
    }

    /// Uses the login token that was valid when the user logged out (the stored one is already gone by then).
    static func unregister(token: String, bearerToken: String) async {
        try? await APIClient.shared.requestEmpty(
            "/devices/\(token)",
            method: "DELETE",
            requiresAuth: false,
            bearerToken: bearerToken
        )
    }
}
