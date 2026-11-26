//
//  DashboardViewModel.swift
//  LuckyStars
//
//  Created by Samara Lima da Silva on 01/06/2026.
//

import Foundation
import EventKit

@Observable
class DashboardViewModel {
    var user: User? = nil
    var couple: Couple? = nil
    var nextDate: PlannedActivity? = nil
    var pendingProposals: [PlannedActivity] = []
    var sentProposals: [PlannedActivity] = []
    var favorites: [Activity] = []
    var isLoading = false
    var errorMessage: String? = nil
    var calendarError: String? = nil
    var showCalendarError = false
    var calendarMessage: String? = nil
    var showCalendarMessage = false
    /// Something arrived since the notifications list was last opened: shows a dot on the bell.
    var hasNewNotifications = false
    private var allPlanned: [PlannedActivity] = []

    // MARK: - Load
    func load() async {
        isLoading = true
        errorMessage = nil

        do {
            user = try await ProfileService.fetchMe()
        } catch {
            guard !error.isCancellation else { isLoading = false; return }
            print("Dashboard user error: \(error)")
            errorMessage = "Could not load your profile. Please try again."
        }

        do {
            couple = try await ProfileService.fetchCouple()
        } catch let error as APIError {
            couple = nil
            if case .serverError(404, _) = error {
                // Not paired yet — expected state, not a failure.
            } else {
                print("Dashboard couple error: \(error)")
                errorMessage = "Could not load your relationship info. Please try again."
            }
        } catch {
            guard !error.isCancellation else { isLoading = false; return }
            couple = nil
            print("Dashboard couple error: \(error)")
        }

        await loadActivities()
        // The wishlist is optional: if favorites can't be loaded the section just stays empty.
        favorites = (try? await ActivityService.fetchFavorites()) ?? []
        isLoading = false
    }

    func loadActivities() async {
        do {
            let all = try await PlannedActivityService.getCoupleActivities().filter { $0.parsedDate != nil }
            let now = Date.now

            nextDate = all
                .filter { $0.isAccepted && ($0.parsedDate ?? .distantPast) > now }
                .sorted { ($0.parsedDate ?? .distantPast) < ($1.parsedDate ?? .distantPast) }
                .first

            // Without the user we can't tell incoming proposals from our own,
            // so show neither (instead of offering Accept on our own proposals).
            allPlanned = all
            refreshNotificationBadge()

            // New or changed dates mean new or changed reminders (asks for permission the first time).
            Task { await ReminderScheduler.refresh(askIfNeeded: true) }

            if let userId = user?.id {
                pendingProposals = all
                    .filter { $0.isPending && $0.plannedByUserId != userId }
                    .sorted { ($0.parsedDate ?? .distantPast) < ($1.parsedDate ?? .distantPast) }

                sentProposals = all
                    .filter { $0.isPending && $0.plannedByUserId == userId }
                    .sorted { ($0.parsedDate ?? .distantPast) < ($1.parsedDate ?? .distantPast) }

                // The red number on the app icon: proposals waiting for your answer.
                PushRegistration.setBadge(pendingProposals.count)
            } else {
                pendingProposals = []
                sentProposals = []
            }
        } catch {
            guard !error.isCancellation else { return }
            print("Dashboard activities error: \(error)")
            errorMessage = "Could not load your dates. Please try again."
        }
    }

    /// Recomputes the dot on the bell from the dates already loaded (no request). Call it after the list was opened.
    func refreshNotificationBadge() {
        hasNewNotifications = NotificationsFeedViewModel.hasNewItems(userId: user?.id, planned: allPlanned)
    }

    // MARK: - Accept
    func accept(proposal: PlannedActivity) async {
        errorMessage = nil
        do {
            _ = try await PlannedActivityService.accept(id: proposal.id)
            await loadActivities()
        } catch {
            print("Accept error: \(error)")
            errorMessage = "Could not accept the proposal. Please try again."
        }
    }

    // MARK: - Decline
    func decline(proposal: PlannedActivity) async {
        errorMessage = nil
        do {
            _ = try await PlannedActivityService.decline(id: proposal.id)
            await loadActivities()
        } catch {
            print("Decline error: \(error)")
            errorMessage = "Could not decline the proposal. Please try again."
        }
    }

    // MARK: - Reschedule
    func reschedule(proposal: PlannedActivity, newDate: Date, note: String?) async {
        errorMessage = nil
        do {
            _ = try await PlannedActivityService.reschedule(id: proposal.id, newDate: newDate, note: note)
            await loadActivities()
        } catch {
            print("Reschedule error: \(error)")
            errorMessage = "Could not send your proposal. Please try again."
        }
    }

    // MARK: - Activity Detail
    func fetchActivity(id: UUID) async -> Activity? {
        do {
            return try await ActivityService.fetchActivity(id: id)
        } catch {
            print("Fetch activity error: \(error)")
            errorMessage = "Could not load the activity details."
            return nil
        }
    }

    // MARK: - Calendar
    func addToCalendar(planned: PlannedActivity) async {
        guard let date = planned.parsedDate else {
            calendarError = "This date has no valid time, so it can't be added to your calendar."
            showCalendarError = true
            return
        }
        let store = EKEventStore()

        do {
            guard try await store.requestFullAccessToEvents() else {
                calendarError = "Please allow calendar access in Settings."
                showCalendarError = true
                return
            }

            if let existingId = CalendarEventStore.eventIdentifier(for: planned.id),
               store.event(withIdentifier: existingId) != nil {
                calendarMessage = "This date is already on your calendar."
                showCalendarMessage = true
                return
            }

            guard let calendar = store.defaultCalendarForNewEvents else {
                calendarError = "No calendar is available to add this date to."
                showCalendarError = true
                return
            }

            // The event lasts as long as the activity (minutes); one hour if we can't tell.
            let minutes = (try? await ActivityService.fetchActivity(id: planned.activityId))?.duration ?? 60

            let event = EKEvent(eventStore: store)
            event.title = planned.activityTitle
            event.startDate = date
            event.endDate = date.addingTimeInterval(TimeInterval(minutes * 60))
            event.calendar = calendar

            try store.save(event, span: .thisEvent)
            if let identifier = event.eventIdentifier {
                CalendarEventStore.setEventIdentifier(identifier, for: planned.id)
            }

            calendarMessage = "Added to your calendar!"
            showCalendarMessage = true
        } catch {
            print("Calendar error: \(error)")
            calendarError = "Could not add to calendar. Please try again."
            showCalendarError = true
        }
    }

    // MARK: - Helpers
    var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date.now)
        switch hour {
        case 5..<12:  return "Good Morning"
        case 12..<17: return "Good Afternoon"
        default:      return "Good Evening"
        }
    }

    var isPaired: Bool { couple?.partner != nil }
    var firstName: String { user?.firstName ?? "" }
    var partnerName: String { couple?.partner?.firstName ?? "" }
}
