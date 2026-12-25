import Komponents
import SwiftUI

struct ExportOptionsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var settingsManager = SettingsManager.shared

    var showsCloseButton: Bool = false

    @State private var includeStartEndTimes: Bool = true
    @State private var includeWorkingHours: Bool = true
    @State private var includeBreakStartEndTimes: Bool = false
    @State private var includeBreakHours: Bool = true
    @State private var includeRemarks: Bool = true

    var body: some View {
        List {
            Section {
                Toggle("ExportOptions.StartEndTimes", isOn: $includeStartEndTimes)
                Toggle("ExportOptions.WorkingHours", isOn: $includeWorkingHours)
                Toggle("ExportOptions.BreakStartEndTimes", isOn: $includeBreakStartEndTimes)
                Toggle("ExportOptions.BreakHours", isOn: $includeBreakHours)
                Toggle("ExportOptions.Remarks", isOn: $includeRemarks)
            } header: {
                Text("ExportOptions.Section.Columns")
            } footer: {
                Text("ExportOptions.Columns.Footer")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Export.Options")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .topBarTrailing) {
                    if #available(iOS 26, *) {
                        Button(role: .close) {
                            dismiss()
                        }
                    } else {
                        CloseButton {
                            dismiss()
                        }
                    }
                }
            }
        }
        .task {
            loadSettings()
        }
        .onChange(of: includeStartEndTimes) { _, _ in
            saveSettings()
        }
        .onChange(of: includeWorkingHours) { _, _ in
            saveSettings()
        }
        .onChange(of: includeBreakStartEndTimes) { _, _ in
            saveSettings()
        }
        .onChange(of: includeBreakHours) { _, _ in
            saveSettings()
        }
        .onChange(of: includeRemarks) { _, _ in
            saveSettings()
        }
    }

    private func loadSettings() {
        let options = settingsManager.exportOptions
        includeStartEndTimes = options.includeStartEndTimes
        includeWorkingHours = options.includeWorkingHours
        includeBreakStartEndTimes = options.includeBreakStartEndTimes
        includeBreakHours = options.includeBreakHours
        includeRemarks = options.includeRemarks
    }

    private func saveSettings() {
        settingsManager.exportOptions = TimesheetExportOptions(
            includeStartEndTimes: includeStartEndTimes,
            includeWorkingHours: includeWorkingHours,
            includeBreakStartEndTimes: includeBreakStartEndTimes,
            includeBreakHours: includeBreakHours,
            includeRemarks: includeRemarks
        )
    }
}
