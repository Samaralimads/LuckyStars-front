//
//  MyDatesView.swift
//  LuckyStars
//
//  Created by Samara Lima da Silva on 20/02/2026.
//

import SwiftUI

enum MyDatesTab {
    case favorites, upcoming, history
}

struct MyDatesView: View {
    @Environment(\.switchTab) private var switchTab
    @State private var selectedTab: MyDatesTab = .favorites
    @State private var favorites: [Activity] = []
    @State private var upcoming: [PlannedActivity] = []
    @State private var history: [PlannedActivity] = []
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    /// After the first load the lists stay on screen while refreshing (see loadAll).
    @State private var hasLoadedOnce = false

    var body: some View {
        Background {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {

                        Text("My Dates")
                            .font(.luckyScreenTitle)
                            .foregroundStyle(Color.ink)
                            .padding(.leading, Spacing.xs)
                      

                    tabPicker

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.luckySubheadline)
                            .foregroundStyle(Color.destructiveRed)
                            .frame(maxWidth: .infinity)
                            .multilineTextAlignment(.center)
                    }

                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else {
                        switch selectedTab {
                        case .favorites:
                            if favorites.isEmpty { emptyState } else { favoritesList }
                        case .upcoming:
                            if upcoming.isEmpty { emptyState } else { upcomingList }
                        case .history:
                            if history.isEmpty { emptyState } else { historyList }
                        }
                    }

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
        }
        .task { await loadAll() }
        .refreshable { await loadAll() }
    }

    // MARK: - Load
    private func loadAll() async {
        // Only the first load replaces the lists with a spinner. Swapping what is on screen while the user
        // pulls to refresh makes iOS cancel the request that is running, which looked like a failed load.
        if !hasLoadedOnce { isLoading = true }
        errorMessage = nil
        let now = Date.now

        do { favorites = try await ActivityService.fetchFavorites() }
        catch {
            // A cancelled request (leaving the screen, a newer refresh) is not a failure.
            if error.isCancellation { isLoading = false; return }
            print("Favorites error: \(error)")
            errorMessage = "Could not load your favorites. Pull down to try again."
        }

        do {
            let all = try await PlannedActivityService.getCoupleActivities()
            upcoming = all
                .filter { $0.isAccepted && ($0.parsedDate ?? .distantPast) > now }
                .sorted { ($0.parsedDate ?? .distantPast) < ($1.parsedDate ?? .distantPast) }
            history = all
                .filter { $0.isAccepted && ($0.parsedDate ?? .distantFuture) <= now }
                .sorted { ($0.parsedDate ?? .distantPast) > ($1.parsedDate ?? .distantPast) }
        } catch {
            if error.isCancellation { isLoading = false; return }
            print("Planned activities error: \(error)")
            errorMessage = "Could not load your dates. Pull down to try again."
        }

        isLoading = false
        hasLoadedOnce = true
    }

    // MARK: - Lists
    private var favoritesList: some View {
        VStack(spacing: 16) {
            ForEach(favorites) { activity in
                NavigationLink(destination: ActivityDetailView(activity: activity)) {
                    ActivityCard(activity: activity)
                }
            }
        }
    }

    private var upcomingList: some View {
        VStack(spacing: 16) {
            ForEach(upcoming) { planned in
                UpcomingDateCard(planned: planned)
            }
        }
    }

    private var historyList: some View {
        VStack(spacing: 16) {
            ForEach(history) { planned in
                UpcomingDateCard(planned: planned)
            }
        }
    }

    // MARK: - Tab Picker
    private var tabPicker: some View {
        HStack(spacing: 4) {
            tabButton(title: "FAVORITES", icon: "heart.fill", tab: .favorites)
            tabButton(title: "UPCOMING", icon: "calendar", tab: .upcoming)
            tabButton(title: "HISTORY", icon: "clock.arrow.circlepath", tab: .history)
        }
        .padding(4)
        .luckyOutline(Capsule())
        .padding(.trailing, Outline.shadowOffset)
    }

    private func tabButton(title: String, icon: String, tab: MyDatesTab) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                selectedTab = tab
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.luckyCaptionStrong)
                Text(title)
                    .font(.luckyCaptionStrong)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.onAccent : Color.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background {
                if isSelected {
                    Capsule().fill(Color.luckyBlueLight)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Empty State
    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(emptyImage)
                .resizable()
                .scaledToFit()
                .frame(height: 140)
                .accessibilityHidden(true)
            Text(emptyTitle)
                .font(.luckyHeadline)
                .foregroundStyle(Color.ink)
            Text(emptySubtitle)
                .font(.luckySubheadline)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
            Button("Discover activities") { switchTab(.discover) }
            .buttonStyle(.luckyPrimary)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }

    private var emptyImage: String {
        switch selectedTab {
        case .favorites: "EmptyFavorites"
        case .upcoming:  "EmptyUpcoming"
        case .history:   "EmptyHistory"
        }
    }

    private var emptyTitle: String {
        switch selectedTab {
        case .favorites: "No favorites yet"
        case .upcoming:  "Nothing planned"
        case .history:   "No dates yet"
        }
    }

    private var emptySubtitle: String {
        switch selectedTab {
        case .favorites: "Save activities you love and find them here."
        case .upcoming:  "Plan your next date and it'll show up here."
        case .history:   "Your completed activities will appear here."
        }
    }
}

#Preview {
    NavigationStack {
        MyDatesView()
    }
}
