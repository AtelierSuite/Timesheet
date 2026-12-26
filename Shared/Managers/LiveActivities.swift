//
//  LiveActivities.swift
//  WorkingHour
//
//  Created by シン・ジャスティン on 2026/02/08.
//

import ActivityKit
import Foundation

/// Main-actor isolated so that concurrent start requests (clock-in side
/// effects, location upkeep fixes, launch refreshes) cannot interleave
/// between checking for an existing activity and requesting a new one —
/// that race produced duplicate live activities for the same session.
@MainActor
class LiveActivities {
    /// Whether `refreshOnLaunch` has already run this process, so its
    /// end-and-restart cycle happens only once per launch.
    private static var hasRefreshedOnLaunch = false

    /// Maximum stale interval allowed by ActivityKit (8 hours from now).
    /// After this point the activity transitions to the stale state,
    /// prompting the user to open the app to refresh it.
    private static let maxStaleInterval: TimeInterval = 8 * 60 * 60

    private static func nextStaleDate() -> Date {
        return Date().addingTimeInterval(maxStaleInterval)
    }

    public static func hasActivity(for entryId: String) -> Bool {
        let activities = Activity<UshioAttributes>.activities
        return activities.contains(where: { $0.attributes.entryId == entryId })
    }

    public static func ensureActivity(with data: WorkSessionData) async {
        guard data.state.clockOutTime == nil else {
            log("LiveActivityManager: Entry is already clocked out, not starting activity")
            return
        }

        if hasActivity(for: data.entryId) {
            log("LiveActivityManager: Activity already exists for entryId \(data.entryId)")
            return
        }

        log("LiveActivityManager: No activity found for entryId \(data.entryId), starting new one")
        await startActivity(with: data)
    }

    /// Ends tracked activities whose entryId differs from `keepEntryId`.
    private static func endActivities(excluding keepEntryId: String?) async {
        let activities = Activity<UshioAttributes>.activities
        for activity in activities where activity.attributes.entryId != keepEntryId {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// On the first call per app launch, refreshes the current session's
    /// activity in place (resetting the stale date) and ends any orphaned
    /// activities. The active activity is never torn down, since a restart may
    /// be impossible (e.g. a background launch from a geofence event) and would
    /// leave it gone. Later calls just ensure the activity exists.
    public static func refreshOnLaunch(with data: WorkSessionData?) async {
        if !hasRefreshedOnLaunch {
            hasRefreshedOnLaunch = true
            log("LiveActivityManager: Refreshing live activities on launch")
            let keepEntryId = data?.state.clockOutTime == nil ? data?.entryId : nil
            await endActivities(excluding: keepEntryId)
            if let data, data.state.clockOutTime == nil {
                await startOrUpdateActivity(with: data)
            }
        } else if let data {
            await ensureActivity(with: data)
        }
    }

    public static func startActivity(with data: WorkSessionData) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            log("LiveActivityManager: Activities are disabled for this app on this device")
            return
        }

        let attributes = UshioAttributes(entryId: data.entryId)
        let content = ActivityContent(state: data.state, staleDate: nextStaleDate())

        // A background start (e.g. from a geofence clock-in) is only allowed
        // while the app is receiving location updates; retry once in case the
        // request races the first location fix.
        for attempt in 1...2 {
            // Callers may have suspended since their own existence check (and
            // the retry sleeps below), so re-check right before requesting.
            // On the main actor there is no suspension between this check and
            // the request, so at most one concurrent caller can win.
            if hasActivity(for: data.entryId) {
                log("LiveActivityManager: Activity already started elsewhere for entryId \(data.entryId)")
                return
            }
            do {
                let activity = try Activity<UshioAttributes>.request(attributes: attributes, content: content)
                log("LiveActivityManager: Started activity \(activity.id) for entryId \(activity.attributes.entryId)")
                return
            } catch {
                log("LiveActivityManager: Error while starting activity (attempt \(attempt)): "
                    + "\(error), \(error.localizedDescription)")
                if attempt == 1 {
                    try? await Task.sleep(for: .seconds(2))
                }
            }
        }
    }

    /// Updates the activity for this session, starting it if it is missing.
    public static func startOrUpdateActivity(with data: WorkSessionData) async {
        if hasActivity(for: data.entryId) {
            await updateActivity(with: data)
        } else {
            await ensureActivity(with: data)
        }
    }

    public static func updateActivity(with data: WorkSessionData) async {
        let content = ActivityContent(state: data.state, staleDate: nextStaleDate())

        let activities = Activity<UshioAttributes>.activities
        log("LiveActivityManager: Looking for activity with entryId: \(data.entryId) in \(activities.count) activities")
        if let activity = activities.first(where: { $0.attributes.entryId == data.entryId }) {
            log("LiveActivityManager: Updating activity content for \(activity.attributes.entryId)")
            await activity.update(content)
        } else {
            log("LiveActivityManager: No matching activity found")
        }
    }

    public static func endActivity(with data: WorkSessionData, immediately: Bool = false) async {
        let dismissDate = Date(timeIntervalSinceNow: 1800)
        let content = ActivityContent(state: data.state, staleDate: immediately ? nil : dismissDate)

        let activities = Activity<UshioAttributes>.activities
        if let activity = activities.first(where: { $0.attributes.entryId == data.entryId }) {
            log("LiveActivityManager: Ending activity \(activity.attributes.entryId)")
            await activity.end(
                content,
                dismissalPolicy: immediately ? .immediate : .after(dismissDate)
            )
        } else {
            log("LiveActivityManager: No matching activity found")
        }
    }
}
