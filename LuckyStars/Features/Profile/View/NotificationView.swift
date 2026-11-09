//
//  NotificationView.swift
//  LuckyStars
//
//  Created by Samara Lima da Silva on 12/02/2026.
//

import SwiftUI
import UserNotifications

struct NotificationView: View {
    @State private var partnerResponse = NotificationPreferences.partnerResponse
    @State private var upcomingActivities = NotificationPreferences.upcomingActivities
    @State private var specialDates = NotificationPreferences.specialDates
    @State private var permission: UNAuthorizationStatus? = nil

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {

        Background{
            ScrollView {
                VStack(spacing: 20) {
                    if permission == .denied {
                        permissionCard(
                            text: "Notifications are turned off for Lucky Stars in iOS Settings, so reminders can't reach you.",
                            button: "Open iOS Settings"
                        ) {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    } else if permission == .notDetermined {
                        permissionCard(
                            text: "Allow notifications so Lucky Stars can remind you about your dates.",
                            button: "Allow notifications"
                        ) {
                            Task {
                                await ReminderScheduler.requestPermission()
                                permission = await ReminderScheduler.authorizationStatus()
                                await ReminderScheduler.refresh()
                            }
                        }
                    }

                    LuckyGroup {
                        NotificationRow(
                            title: "Partner response",
                            subtitle: "Show your partner's proposals and replies in your notifications list",
                            isOn: $partnerResponse
                        )

                        NotificationRow(
                            title: "Upcoming activities",
                            subtitle: "Remind me the day before a planned date",
                            isOn: $upcomingActivities
                        )

                        NotificationRow(
                            title: "Special dates",
                            subtitle: "Remind me before our anniversary and my important dates",
                            isOn: $specialDates
                        )
                    }

                    #if DEBUG
                    Button("Send a test reminder (test builds only)") {
                        Task { await ReminderScheduler.sendTest() }
                    }
                    .buttonStyle(.luckySecondary)
                    .padding(.trailing, Outline.shadowOffset)
                    #endif
                }
                .padding(.horizontal, 20)
                .padding(.top, 90)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .luckyBackButton(title: "Notifications")
        .task { permission = await ReminderScheduler.authorizationStatus() }
        // Coming back from iOS Settings: check again.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { permission = await ReminderScheduler.authorizationStatus() }
            }
        }
        .onChange(of: partnerResponse) { _, newValue in
            NotificationPreferences.partnerResponse = newValue
        }
        .onChange(of: upcomingActivities) { _, newValue in
            NotificationPreferences.upcomingActivities = newValue
            Task { await ReminderScheduler.refresh(askIfNeeded: true) }
        }
        .onChange(of: specialDates) { _, newValue in
            NotificationPreferences.specialDates = newValue
            Task { await ReminderScheduler.refresh(askIfNeeded: true) }
        }
    }

    private func permissionCard(text: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: Spacing.m) {
            Text(text)
                .font(.luckyBody)
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.center)

            Button(button, action: action)
                .buttonStyle(.luckyPrimaryCompact)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .luckyCard()
        .padding(.trailing, Outline.shadowOffset)
    }
}

private struct NotificationRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.luckyBodyStrong)
                    .foregroundStyle(Color.ink)

                Text(subtitle)
                    .font(.luckySubheadline)
                    .foregroundStyle(Color.inkSecondary)
            }

            Spacer()

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(Color.luckyBlue)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }
}

#Preview {
    NotificationView()
}
