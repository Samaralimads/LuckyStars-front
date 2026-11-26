//
//  ProfileViewModel.swift
//  LuckyStars
//
//  Created by Samara Lima da Silva on 20/05/2026.
//

import Foundation
import UIKit
import SwiftUI

@Observable
class ProfileViewModel {
    var user: User? = nil
    var couple: Couple? = nil
    /// The partner's photo. Starts with the copy saved on this phone, so it shows at once.
    var partnerImage: UIImage? = PartnerImageStore.load()
    var importantDates: [ImportantDate] = []
    var isLoading: Bool = false
    var errorMessage: String? = nil
    var isPaired: Bool { couple?.partner != nil }
    var isSaving: Bool = false
    var saveError: String? = nil
    var isDeleting: Bool = false
    var deleteError: String? = nil

    // MARK: - Load all profile data
    func load() async {
        isLoading = true
        errorMessage = nil

        do {
            user = try await ProfileService.fetchMe()
        } catch {
            guard !error.isCancellation else { isLoading = false; return }
            errorMessage = error.localizedDescription
        }

        do {
            couple = try await ProfileService.fetchCouple()
        } catch {
            guard !error.isCancellation else { isLoading = false; return }
            couple = nil
        }

        do {
            let dates = try await ProfileService.fetchImportantDates()
            importantDates = dates.map { importantDate(from: $0) }
        } catch {
            guard !error.isCancellation else { isLoading = false; return }
            importantDates = []
        }

        isLoading = false
    }

    // MARK: - Unpair
    /// Ends the couple for both people. Returns nil on success, or the message to show.
    func unpair() async -> String? {
        do {
            try await CoupleService.unpair()
            // Each person now has a couple of their own (just themselves in it).
            couple = try? await ProfileService.fetchCouple()
            partnerImage = nil
            PartnerImageStore.clear()
            return nil
        } catch let error as APIError {
            print("Unpair error: \(error)")
            return error.errorDescription ?? "Couldn't unpair. Please try again."
        } catch {
            print("Unpair error: \(error)")
            return "Couldn't unpair. Please try again."
        }
    }

    // MARK: - Photos
    /// Refreshes the partner's photo from the server (or clears it when they have none / there is no partner).
    func loadPhotos() async {
        guard couple?.partner?.hasProfilePicture == true else {
            partnerImage = nil
            PartnerImageStore.clear()
            return
        }
        do {
            if let image = try await ProfileService.fetchPartnerPicture() {
                partnerImage = image
                PartnerImageStore.save(image)
            }
        } catch {
            if !error.isCancellation { print("Partner photo error: \(error)") }
        }
    }

    /// The user's own photo from the server, for a phone that doesn't have it yet (new phone, reinstall).
    func downloadMyPicture() async -> UIImage? {
        do {
            guard let image = try await ProfileService.fetchMyPicture() else { return nil }
            ProfileImageStore.save(image)
            return image
        } catch {
            if !error.isCancellation { print("My photo error: \(error)") }
            return nil
        }
    }

    func uploadMyPicture(_ image: UIImage) async {
        do {
            try await ProfileService.uploadMyPicture(image)
        } catch {
            guard !error.isCancellation else { return }
            print("Upload photo error: \(error)")
            errorMessage = "Couldn't upload your photo. Please try again."
        }
    }

    // MARK: - Save profile
    func saveProfile(firstName: String, email: String) async {
        isSaving = true
        saveError = nil
        defer { isSaving = false }

        do {
            user = try await ProfileService.updateMe(
                firstName: firstName.isEmpty ? nil : firstName,
                email: email.isEmpty ? nil : email
            )
        } catch let error as APIError {
            saveError = error.errorDescription ?? "Could not save your changes. Please try again."
        } catch {
            saveError = "Could not save your changes. Please try again."
        }
    }

    // MARK: - Update anniversary
    /// Saves the anniversary for both partners. Returns nil on success, or a message to show.
    func updateAnniversary(_ date: Date) async -> String? {
        do {
            couple = try await CoupleService.updateRelationshipStartDate(date)
            return nil
        } catch let error as APIError {
            print("Update anniversary error: \(error)")
            return error.errorDescription ?? "Could not save the anniversary. Please try again."
        } catch {
            print("Update anniversary error: \(error)")
            return "Could not save the anniversary. Please try again."
        }
    }

    // MARK: - Delete account
    func deleteAccount() async -> Bool {
        isDeleting = true
        deleteError = nil
        defer { isDeleting = false }

        do {
            try await APIClient.shared.requestEmpty("/users/me", method: "DELETE")
            return true
        } catch {
            print("Delete account error: \(error)")
            deleteError = "Could not delete your account. Please try again."
            return false
        }
    }

    // MARK: - Add important date
    func addImportantDate(label: String, date: Date, repeatsYearly: Bool, reminderDaysBefore: Int?) async {
        do {
            let response = try await ProfileService.createImportantDate(
                label: label,
                date: APIDate.dayString(from: date),
                repeatYearly: repeatsYearly,
                reminderDaysBefore: reminderDaysBefore
            )
            importantDates.append(importantDate(from: response))
            Task { await ReminderScheduler.refresh(askIfNeeded: true) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Update important date
    func updateImportantDate(_ importantDate: ImportantDate) async {
        do {
            let response = try await ProfileService.updateImportantDate(
                id: importantDate.id,
                label: importantDate.label,
                date: APIDate.dayString(from: importantDate.date),
                repeatYearly: importantDate.repeatsYearly,
                reminderDaysBefore: importantDate.reminderDaysBefore
            )
            if let index = importantDates.firstIndex(where: { $0.id == importantDate.id }) {
                importantDates[index] = self.importantDate(from: response)
                Task { await ReminderScheduler.refresh(askIfNeeded: true) }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Delete important date
    func deleteImportantDate(_ importantDate: ImportantDate) async {
        do {
            try await ProfileService.deleteImportantDate(id: importantDate.id)
            importantDates.removeAll { $0.id == importantDate.id }
            Task { await ReminderScheduler.refresh() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Helpers
    private func importantDate(from response: ProfileService.ImportantDateResponse) -> ImportantDate {
        ImportantDate(
            id: response.id,
            label: response.label,
            date: parsedDate(response.date),
            repeatsYearly: response.repeatYearly ?? false,
            reminderDaysBefore: (response.reminderEnabled ?? false) ? response.reminderDaysBefore : nil
        )
    }

    var anniversaryDate: Date {
        guard let dateString = couple?.relationshipStartDate else { return Date.now }
        return parsedDate(dateString)
    }

    var partner1Initial: String {
        String((user?.firstName ?? "?").prefix(1).uppercased())
    }

    var partner2Initial: String? {
        guard let partnerName = couple?.partner?.firstName else { return nil }
        return String(partnerName.prefix(1).uppercased())
    }

    var displayName: String {
        guard let user else { return "" }
        if let partner = couple?.partner {
            return "\(user.firstName) & \(partner.firstName)"
        }
        return user.firstName
    }

    private func parsedDate(_ string: String) -> Date {
        APIDate.day(from: string) ?? Date.now
    }
}
