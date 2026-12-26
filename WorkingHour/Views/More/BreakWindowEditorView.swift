//
//  BreakWindowEditorView.swift
//  WorkingHour
//
//  Created by Assistant on 2026/06/20.
//

import SwiftData
import SwiftUI

struct BreakWindowEditorView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    var breakWindow: BreakWindow?

    @State private var startTime: Date = Date(secondsSinceMidnight: 12 * 3600)
    @State private var endTime: Date = Date(secondsSinceMidnight: 13 * 3600)
    @State private var isEnabled: Bool = true

    private var isEditing: Bool {
        breakWindow != nil
    }

    var body: some View {
        List {
            Section {
                DatePicker(
                    "BreakWindow.Start",
                    selection: $startTime,
                    displayedComponents: .hourAndMinute
                )
                DatePicker(
                    "BreakWindow.End",
                    selection: $endTime,
                    displayedComponents: .hourAndMinute
                )
            } header: {
                Text("BreakWindow.Section.TimeRange")
            } footer: {
                Text("BreakWindow.TimeRange.Footer")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("BreakWindow.Enabled", isOn: $isEnabled)
            }
        }
        .navigationTitle(isEditing ? "BreakWindow.Edit" : "BreakWindow.Add")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm) {
                    save()
                }
            }
        }
        .task {
            if let breakWindow {
                startTime = Date(secondsSinceMidnight: breakWindow.startSeconds)
                endTime = Date(secondsSinceMidnight: breakWindow.endSeconds)
                isEnabled = breakWindow.isEnabled
            }
        }
    }

    private func save() {
        let startSeconds = startTime.secondsSinceMidnight
        let endSeconds = endTime.secondsSinceMidnight

        if let breakWindow {
            breakWindow.startSeconds = startSeconds
            breakWindow.endSeconds = endSeconds
            breakWindow.isEnabled = isEnabled
        } else {
            let newWindow = BreakWindow(startSeconds: startSeconds, endSeconds: endSeconds)
            newWindow.isEnabled = isEnabled
            modelContext.insert(newWindow)
        }

        try? modelContext.save()
        Task {
            await NotificationManager.shared.refreshBreakReminders()
        }
        dismiss()
    }
}
