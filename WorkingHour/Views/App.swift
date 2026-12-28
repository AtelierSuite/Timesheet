//
//  WorkingHourApp.swift
//  WorkingHour
//
//  Created by シン・ジャスティン on 2024/10/09.
//

import Komponents
import SwiftData
import SwiftUI

#if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
@main
struct WorkingHourApp: App {
    @StateObject var navigator = Navigator<TabType, ViewPath>()

    init() {
        ScreenshotSessions.seed(in: SharedModelContainer.shared.container.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(navigator)
                .modelContainer(SharedModelContainer.shared.container)
        }
    }
}
#else
@main
struct WorkingHourApp: App {

    // Wires up managers at launch, including background launches for
    // location events where no scene is created.
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @StateObject var navigator = Navigator<TabType, ViewPath>()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .onAppear {
                    checkAndRestoreLiveActivity()
                    refreshClockInRemindersIfNeeded()
                    Task {
                        await NotificationManager.shared.refreshBreakReminders()
                    }
                }
        }
        .environmentObject(navigator)
        .modelContainer(SharedModelContainer.shared.container)
        .onChange(of: navigator.selectedTab) { _, _ in
            navigator.saveToDefaults()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                checkAndRestoreLiveActivity()
                // Self-heal session upkeep after manual timesheet edits.
                GeofencingManager.shared.syncSessionUpkeep()
            }
        }
    }

    private func checkAndRestoreLiveActivity() {
        let sessionData = ClockService.shared.activeEntry()?.toWorkSessionData()
        Task {
            await LiveActivities.refreshOnLaunch(with: sessionData)
        }
    }

    /// Re-schedules clock-in reminders if they are enabled and were last
    /// scheduled more than 7 days ago (or have never been scheduled).
    private func refreshClockInRemindersIfNeeded() {
        let settings = SettingsManager.shared
        guard settings.clockInReminderEnabled || settings.clockOutReminderEnabled else { return }

        let needsRefresh: Bool
        if let lastScheduled = settings.notificationsLastScheduledDate {
            let daysSinceLastScheduled = Calendar.current.dateComponents(
                [.day], from: lastScheduled, to: Date()
            ).day ?? 0
            needsRefresh = daysSinceLastScheduled >= 7
        } else {
            needsRefresh = true
        }

        guard needsRefresh else { return }

        Task {
            if settings.clockInReminderEnabled {
                await NotificationManager.shared.scheduleClockInReminders(at: settings.clockInReminderTimeComponents)
            }
            if settings.clockOutReminderEnabled {
                await NotificationManager.shared.scheduleClockOutReminder(at: settings.clockOutReminderTimeComponents)
            }
            settings.notificationsLastScheduledDate = Date()
        }
    }
}
#endif
