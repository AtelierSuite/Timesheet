//
//  MoreView.swift
//  Working Hour
//
//  Created by シン・ジャスティン on 2024/10/12.
//

import Komponents
import SwiftUI
import WidgetKit

struct MoreView: View {
    @State var settingsManager = SettingsManager.shared
    @State var dataManager = DataManager.shared

    @State private var workingHours: Double = 8.0
    @State private var breakMinutes: Double = 60.0
    @State private var overtimeBasis: OvertimeBasis = .session
    @State private var roundingMinutes: Int = 0

    private let selectableRoundingMinutes: [Int] = [5, 10, 15, 30]

    var body: some View {
        NavigationStack {
            MoreList(repoName: "AtelierSuite/Timesheet") {
                Section {
                    NavigationLink("Workplace.Title") {
                        WorkplacesView()
                    }
                } header: {
                    Text("Settings.Section.Geofencing")
                } footer: {
                    Text("Settings.Geofencing.Footer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    NavigationLink("Settings.Section.Notifications") {
                        NotificationsSettingsView()
                    }
                } header: {
                    Text("Settings.Section.Notifications")
                } footer: {
                    Text("Settings.Notifications.Footer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    VStack(alignment: .leading, spacing: 8.0) {
                        HStack {
                            Text("Settings.WorkingHours")
                            Spacer()
                            Text(String(format: "%.1f", workingHours) + " " + String(localized: "Settings.Hours"))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $workingHours, in: 1...12, step: 0.5)
                            .tint(.accent)
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 8.0) {
                        HStack {
                            Text("Settings.DefaultBreak")
                            Spacer()
                            Text(String(format: "%.0f", breakMinutes) + " " + String(localized: "Settings.Minutes"))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $breakMinutes, in: 0...120, step: 15)
                            .tint(.orange)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Settings.Section.WorkingTimeAndBreak")
                } footer: {
                    Text("Settings.WorkingHours.Footer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Picker("Settings.OvertimeBasis.Title", selection: $overtimeBasis) {
                        Text("Settings.OvertimeBasis.Session")
                            .tag(OvertimeBasis.session)
                        Text("Settings.OvertimeBasis.Day")
                            .tag(OvertimeBasis.day)
                    }
                } header: {
                    Text("Shared.Overtime")
                } footer: {
                    Text("Settings.OvertimeBasis.Footer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Picker("Settings.Rounding.Title", selection: $roundingMinutes) {
                        Text("Settings.Rounding.Off")
                            .tag(0)
                        ForEach(selectableRoundingMinutes, id: \.self) { minutes in
                            Text("Settings.Rounding.Minutes.\(minutes)")
                                .tag(minutes)
                        }
                    }
                } header: {
                    Text("Settings.Section.Rounding")
                } footer: {
                    Text("Settings.Rounding.Footer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    NavigationLink("Export.Options") {
                        ExportOptionsView()
                    }
                } header: {
                    Text("Settings.Section.Export")
                } footer: {
                    Text("Settings.Export.Footer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                #if DEBUG
                Section {
                    Button("Populate Sample Data") {
                        dataManager.populateSampleData()
                    }
                    Button("Clear All Data", role: .destructive) {
                        dataManager.clearAllData()
                    }
                } header: {
                    Text(verbatim: "Debug")
                }
                #endif

            }
            .navigationTitle("ViewTitle.More")
            .toolbarTitleDisplayMode(.inlineLarge)
            .task {
                loadSettings()
            }
            .onChange(of: workingHours) { _, _ in
                saveSettings()
            }
            .onChange(of: breakMinutes) { _, _ in
                saveSettings()
            }
            .onChange(of: overtimeBasis) { _, _ in
                saveSettings()
                refreshActiveSession()
            }
            .onChange(of: roundingMinutes) { _, _ in
                saveSettings()
            }
        }
    }

    private func loadSettings() {
        workingHours = settingsManager.standardWorkingHours / 3600.0
        breakMinutes = settingsManager.defaultBreakDuration / 60.0
        overtimeBasis = settingsManager.overtimeBasis
        roundingMinutes = settingsManager.timeRoundingMinutes
    }

    private func saveSettings() {
        settingsManager.standardWorkingHours = workingHours * 3600
        settingsManager.defaultBreakDuration = breakMinutes * 60
        settingsManager.overtimeBasis = overtimeBasis
        settingsManager.timeRoundingMinutes = roundingMinutes
    }

    private func refreshActiveSession() {
        WidgetCenter.shared.reloadAllTimelines()
        guard let sessionData = ClockService.shared.activeEntry()?.toWorkSessionData() else { return }
        Task {
            await LiveActivities.updateActivity(with: sessionData)
        }
    }
}
