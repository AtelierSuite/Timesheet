//
//  Widget.swift
//  WorkingHour
//
//  Created by シン・ジャスティン on 2026/02/08.
//

import SwiftUI
import WidgetKit

struct UshioLiveActivity: Widget {
    /// Tint reflecting the session state: blue while working, orange on
    /// break, and red once the break exceeds its configured duration.
    private func sessionTint(_ state: UshioAttributes.ContentState) -> Color {
        guard state.isOnBreak else { return .blue }
        return state.isExceedingBreak ? .red : .orange
    }

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: UshioAttributes.self) { context in
            LiveActivityView(context: context)
                .activityBackgroundTint(Color.clear)
                .activitySystemActionForegroundColor(Color.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2.0) {
                        Text("TimeClock.Work.ClockIn")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(context.state.clockInTime, style: .time)
                            .font(.headline)
                            .fontWeight(.semibold)
                    }
                    .padding(.leading, 4.0)
                    .padding(.top, 2.0)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        if context.state.isOnBreak {
                            let exceeding = context.state.isExceedingBreak
                            Text(exceeding ? "Shared.BreakOvertime" : "Shared.Break")
                                .font(.caption2)
                                .foregroundStyle(exceeding ? .red : .orange)
                                .multilineTextAlignment(.trailing)
                            if let breakStartTime = context.state.breakStartTime {
                                Text(breakStartTime, style: .relative)
                                    .font(.headline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(exceeding ? .red : .orange)
                                    .multilineTextAlignment(.trailing)
                            }
                        } else {
                            Text("TimeClock.Work.Working")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing)
                            Text(context.state.clockInTime, style: .relative)
                                .font(.headline)
                                .fontWeight(.semibold)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 4.0)
                    .padding(.top, 2.0)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // When the activity has gone stale, StaleWarningView
                    // takes the place of the action buttons.
                    if context.isStale && context.state.clockOutTime == nil {
                        StaleWarningView()
                            .padding(.top, 8)
                    } else {
                        HStack(spacing: 8) {
                            if context.state.isOnBreak {
                                Button(intent: EndBreakIntent(entryId: context.attributes.entryId)) {
                                    Label {
                                        Text("TimeClock.Break.End")
                                    } icon: {
                                        Image(systemName: "arrowshape.turn.up.backward.badge.clock.fill")
                                    }
                                    .font(.body)
                                    .fontWeight(.semibold)
                                    .padding(.vertical, 4)
                                    .frame(maxWidth: .infinity)
                                }
                                .tint(.red)
                                .buttonStyle(.bordered)
                            } else {
                                Button(intent: StartBreakIntent(entryId: context.attributes.entryId)) {
                                    Label {
                                        Text("Shared.Break")
                                    } icon: {
                                        Image(systemName: "cup.and.heat.waves.fill")
                                    }
                                    .font(.body)
                                    .fontWeight(.semibold)
                                    .padding(.vertical, 4)
                                    .frame(maxWidth: .infinity)
                                }
                                .tint(.orange)
                                .buttonStyle(.bordered)

                                Button(intent: ClockOutIntent(entryId: context.attributes.entryId)) {
                                    Label {
                                        Text("TimeClock.Work.ClockOut")
                                    } icon: {
                                        Image(systemName: "stop.fill")
                                    }
                                    .font(.body)
                                    .fontWeight(.semibold)
                                    .padding(.vertical, 4)
                                    .frame(maxWidth: .infinity)
                                }
                                .tint(.red)
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.top, 8)
                    }
                }
            } compactLeading: {
                if context.state.isOnBreak {
                    Image(systemName: "cup.and.heat.waves.fill")
                        .foregroundStyle(sessionTint(context.state))
                } else {
                    Image(systemName: "clock.fill")
                        .foregroundStyle(.blue)
                }
            } compactTrailing: {
                if context.state.isOnBreak {
                    let workingTime: TimeInterval = {
                        if let breakStartTime = context.state.breakStartTime {
                            return breakStartTime.timeIntervalSince(context.state.clockInTime)
                                - context.state.totalBreakTime
                        }
                        return 0
                    }()
                    let total = max(context.state.standardWorkingHours, 1)
                    ProgressView(
                        value: min(max(workingTime, 0), total),
                        total: total
                    )
                    .progressViewStyle(.circular)
                    .tint(sessionTint(context.state))
                    .padding(.leading, 4.0)
                } else {
                    let adjustedStart = context.state.clockInTime
                        .addingTimeInterval(context.state.totalBreakTime)
                    ProgressView(
                        timerInterval: adjustedStart...context.state.endWorkDate,
                        countsDown: false
                    ) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.circular)
                    .tint(.blue)
                    .padding(.leading, 4.0)
                }
            } minimal: {
                Image(systemName: context.state.isOnBreak ? "cup.and.heat.waves.fill" : "clock.fill")
                    .foregroundStyle(sessionTint(context.state))
            }
            .keylineTint(sessionTint(context.state))
        }
        // Opts into the Smart Stack on a paired Apple Watch, which renders
        // the small activity family instead of recomposited compact views.
        .supplementalActivityFamilies([.small])
    }
}
