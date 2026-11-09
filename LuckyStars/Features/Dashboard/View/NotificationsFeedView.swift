//
//  NotificationsFeedView.swift
//  LuckyStars
//
//  The list behind the dashboard bell: your partner's proposals and replies, and dates coming up.
//

import SwiftUI

struct NotificationsFeedView: View {
    @State private var viewModel = NotificationsFeedViewModel()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.switchTab) private var switchTab

    var body: some View {
        Background {
            if viewModel.isLoading && viewModel.items.isEmpty {
                ProgressView()
            } else if let errorMessage = viewModel.errorMessage, viewModel.items.isEmpty {
                VStack(spacing: Spacing.m) {
                    Text(errorMessage)
                        .font(.luckySubheadline)
                        .foregroundStyle(Color.destructiveRed)
                        .multilineTextAlignment(.center)

                    Button("Try again") {
                        Task { await viewModel.load() }
                    }
                    .buttonStyle(.luckyPrimaryCompact)
                }
                .padding(.horizontal, 24)
            } else if viewModel.items.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LuckyGroup {
                        ForEach(viewModel.items) { item in
                            Button {
                                dismiss()
                                switchTab(item.target)
                            } label: {
                                FeedRow(item: item)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 90)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
                .refreshable { await viewModel.load() }
            }
        }
        .luckyBackButton(title: "Notifications")
        .task { await viewModel.load() }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image("EmptyNotifications")
                .resizable()
                .scaledToFit()
                .frame(width: 180, height: 180)
                .accessibilityHidden(true)

            Text("All caught up")
                .font(.luckyHeadline)
                .foregroundStyle(Color.ink)

            Text("Replies from your partner and dates coming up will show up here.")
                .font(.luckySubheadline)
                .foregroundStyle(Color.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
    }
}

private struct FeedRow: View {
    let item: FeedItem

    var body: some View {
        HStack(spacing: Spacing.m) {
            Image(systemName: item.icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.luckyBlue)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.luckyBlueTint))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.luckyBodyStrong)
                    .foregroundStyle(Color.ink)
                    .multilineTextAlignment(.leading)

                if let subtitle = item.subtitle {
                    Text(subtitle)
                        .font(.luckySubheadline)
                        .foregroundStyle(Color.inkSecondary)
                        .multilineTextAlignment(.leading)
                }
            }

            Spacer(minLength: 0)

            if item.isNew {
                Circle()
                    .fill(Color.luckyBlue)
                    .frame(width: 10, height: 10)
                    .accessibilityLabel("New")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

#Preview {
    NavigationStack {
        NotificationsFeedView()
    }
}
