//
//  NotificationsFeedViewModel.swift
//  LuckyStars
//
//  Builds the list behind the dashboard bell from data the app already has: the partner's proposals
//  and replies, dates coming up, and the anniversary and important dates coming up.
//  Nothing is stored on the server.
//

import Foundation

struct FeedItem: Identifiable {
    let id: String
    let icon: String
    let title: String
    let subtitle: String?
    /// Where tapping the item goes.
    let target: AppTab
    /// Not seen yet: it happened after the list was last opened.
    let isNew: Bool
    /// Sort group (lower comes first) and moment inside the group.
    fileprivate let group: Int
    fileprivate let sortDate: Date
}

@Observable
class NotificationsFeedViewModel {
    var items: [FeedItem] = []
    var isLoading = false
    var errorMessage: String? = nil

    private static let recentDays = 14
    private static let upcomingDays = 7
    private static let specialDays = 14

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        async let me = try? ProfileService.fetchMe()
        async let couple = try? ProfileService.fetchCouple()
        async let planned = try? PlannedActivityService.getCoupleActivities()
        async let importantDates = try? ProfileService.fetchImportantDates()
        let (meResult, coupleResult, plannedResult, datesResult) = await (me, couple, planned, importantDates)

        // Nothing came back at all: the connection is the problem, not an empty list.
        if meResult == nil && plannedResult == nil && datesResult == nil {
            errorMessage = "Couldn't load your notifications. Please try again."
            return
        }

        let previouslyOpened = NotificationPreferences.feedLastOpened
        let cleared = NotificationPreferences.clearedFeedItems
        items = Self.buildItems(
            userId: meResult?.id,
            partnerName: coupleResult?.partner?.firstName ?? "Your partner",
            planned: plannedResult ?? [],
            importantDates: datesResult ?? [],
            anniversary: coupleResult.flatMap { APIDate.day(from: $0.relationshipStartDate) },
            previouslyOpened: previouslyOpened
        ).filter { !cleared.contains($0.id) }

        // From now on, what is in the list counts as seen.
        NotificationPreferences.feedLastOpened = .now
    }

    // MARK: - Clearing
    /// Takes one row out of the list. Only the row goes: a proposal still waits on the dashboard.
    func clear(_ item: FeedItem) {
        NotificationPreferences.clearedFeedItems.insert(item.id)
        items.removeAll { $0.id == item.id }
    }

    /// Takes everything that is showing out of the list.
    func clearAll() {
        NotificationPreferences.clearedFeedItems.formUnion(items.map(\.id))
        items = []
    }

    // MARK: - Is there anything new?
    /// For the dot on the dashboard bell. Same rules as the dots inside the list: a proposal or a reply that
    /// came in after the list was last opened. (Dates and anniversaries coming up are never "new".)
    static func hasNewItems(userId: UUID?, planned: [PlannedActivity]) -> Bool {
        buildItems(
            userId: userId,
            partnerName: "",
            planned: planned,
            importantDates: [],
            anniversary: nil,
            previouslyOpened: NotificationPreferences.feedLastOpened
        ).contains { $0.isNew && !NotificationPreferences.clearedFeedItems.contains($0.id) }
    }

    // MARK: - Items
    private static func buildItems(
        userId: UUID?,
        partnerName: String,
        planned: [PlannedActivity],
        importantDates: [ProfileService.ImportantDateResponse],
        anniversary: Date?,
        previouslyOpened: Date?
    ) -> [FeedItem] {
        let now = Date.now
        let calendar = Calendar.current
        var result: [FeedItem] = []

        func isNew(_ date: Date?) -> Bool {
            guard let date else { return false }
            guard let previouslyOpened else { return true }
            return date > previouslyOpened
        }

        // The partner's proposals and replies.
        if NotificationPreferences.partnerResponse, let userId {
            for item in planned {
                let when = item.parsedDate.map { $0.formatted(date: .abbreviated, time: .shortened) }

                if item.isPending && item.plannedByUserId != userId {
                    let created = item.createdAt.flatMap { APIDate.dateTime(from: $0) } ?? now
                    result.append(FeedItem(
                        id: "proposal-\(item.id)",
                        icon: "calendar.badge.plus",
                        title: "\(partnerName) proposed \(item.activityTitle)",
                        subtitle: when,
                        target: .dashboard,
                        isNew: isNew(created),
                        group: 0,
                        sortDate: created
                    ))
                } else if item.plannedByUserId == userId, !item.isPending,
                          let answered = item.responseDate.flatMap({ APIDate.dateTime(from: $0) }),
                          let age = calendar.dateComponents([.day], from: answered, to: now).day,
                          age <= recentDays {
                    result.append(FeedItem(
                        id: "reply-\(item.id)",
                        icon: item.isAccepted ? "checkmark.circle.fill" : "arrow.uturn.left.circle",
                        title: item.isAccepted
                            ? "\(partnerName) accepted \(item.activityTitle)"
                            : "\(partnerName) replied to \(item.activityTitle)",
                        subtitle: item.isAccepted ? when : "They can't make it, or suggested another time",
                        target: item.isAccepted ? .myDates : .dashboard,
                        isNew: isNew(answered),
                        group: 1,
                        sortDate: answered
                    ))
                }
            }
        }

        // Dates coming up soon.
        if NotificationPreferences.upcomingActivities {
            for item in planned where item.isAccepted {
                guard let date = item.parsedDate, date > now,
                      let days = calendar.dateComponents(
                        [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)
                      ).day,
                      days <= upcomingDays
                else { continue }

                result.append(FeedItem(
                    id: "upcoming-\(item.id)",
                    icon: "clock.fill",
                    title: "\(item.activityTitle) is \(ReminderScheduler.daysText(days).lowercased())",
                    subtitle: date.formatted(date: .abbreviated, time: .shortened),
                    target: .myDates,
                    isNew: false,
                    group: 2,
                    sortDate: date
                ))
            }
        }

        // The anniversary and important dates coming up soon.
        if NotificationPreferences.specialDates {
            func addSpecial(id: String, title: String, occurrence: Date?, extra: String? = nil) {
                guard let occurrence,
                      let days = calendar.dateComponents(
                        [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: occurrence)
                      ).day,
                      days >= 0, days <= specialDays
                else { return }

                result.append(FeedItem(
                    // With the year: clearing "Your anniversary" hides this year's row, and it returns next year.
                    id: "\(id)-\(calendar.component(.year, from: occurrence))",
                    icon: "heart.fill",
                    title: title,
                    subtitle: [ReminderScheduler.daysText(days), extra].compactMap { $0 }.joined(separator: " · "),
                    target: .profile,
                    isNew: false,
                    group: 3,
                    sortDate: occurrence
                ))
            }

            if let anniversary {
                let occurrence = ReminderScheduler.nextOccurrence(of: anniversary, from: now, calendar: calendar)
                let years = occurrence.map { calendar.component(.year, from: $0) - calendar.component(.year, from: anniversary) }
                addSpecial(
                    id: "anniversary",
                    title: "Your anniversary",
                    occurrence: occurrence,
                    extra: years.flatMap { $0 > 0 ? "\($0) \($0 == 1 ? "year" : "years") together" : nil }
                )
            }

            for item in importantDates {
                guard let day = APIDate.day(from: item.date) else { continue }
                let occurrence = (item.repeatYearly ?? false)
                    ? ReminderScheduler.nextOccurrence(of: day, from: now, calendar: calendar)
                    : day
                addSpecial(id: "important-\(item.id)", title: item.label, occurrence: occurrence)
            }
        }

        return result.sorted {
            $0.group != $1.group
                ? $0.group < $1.group
                // New proposals and replies: latest first. Dates coming up: soonest first.
                : ($0.group <= 1 ? $0.sortDate > $1.sortDate : $0.sortDate < $1.sortDate)
        }
    }
}
