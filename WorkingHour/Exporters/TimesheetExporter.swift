//
//  TimesheetExporter.swift
//  WorkingHour
//
//  Created by Assistant on 2026/02/07.
//

import Foundation
import SwiftData
import SwiftUI
import xlsxwriter

let documentsURL = FileManager.default.url(forUbiquityContainerIdentifier: nil)?.appendingPathComponent("Documents") ??
FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
let exportsFolderURL = documentsURL.appendingPathComponent("Exports")

enum TimesheetExportFormat {
    case timesheetExcel
    case timesheetCSV
    case timesheetPDF
    case overtimeExcel
    case overtimeCSV
}

// MARK: - Timesheet & Overtime Exporter

@MainActor
struct TimesheetExporter {
    let modelContext: ModelContext
    let settingsManager: SettingsManager
    let options: TimesheetExportOptions

    init(
        modelContext: ModelContext,
        settingsManager: SettingsManager,
        options: TimesheetExportOptions? = nil
    ) {
        self.modelContext = modelContext
        self.settingsManager = settingsManager
        self.options = options ?? settingsManager.exportOptions
    }

    /// Rounding interval applied to punches in exports (0 = off).
    var roundingMinutes: Int {
        settingsManager.timeRoundingMinutes
    }

    /// Generates the requested export for the given month/year and returns the file URL, or `nil` on failure.
    func export(_ format: TimesheetExportFormat, month: Int, year: Int) -> URL? {
        switch format {
        case .timesheetExcel: exportTimesheetToExcel(month: month, year: year)
        case .timesheetCSV: exportTimesheetToCSV(month: month, year: year)
        case .timesheetPDF: exportTimesheetToPDF(month: month, year: year)
        case .overtimeExcel: exportOvertimeToExcel(month: month, year: year)
        case .overtimeCSV: exportOvertimeToCSV(month: month, year: year)
        }
    }

    func fetchEntries(month: Int, year: Int) -> [ClockEntry] {
        WorkSessionStore.entries(in: WorkSessionStore.month(month, year: year), context: modelContext)
    }

    func workedSessions(_ entries: [ClockEntry]) -> [WorkedSession] {
        EarningsCalculator.sessions(
            entries,
            standardWorkingHours: settingsManager.standardWorkingHours,
            overtimeBasis: settingsManager.overtimeBasis,
            roundingMinutes: roundingMinutes
        )
    }

    // MARK: - CSV

    func exportTimesheetToCSV(month: Int, year: Int) -> URL? {
        createExportsFolder()
        let filename = exportFilename(prefix: "Timesheet", extension: "csv", month: month, year: year)
        let exportURL = exportsFolderURL.appendingPathComponent(filename)

        var csvContent = ""

        let columns = options.activeColumns
        let headers = columns.map(\.headerTitle)
        csvContent += headers.map { escapeCSV($0) }.joined(separator: ",") + "\n"

        let entries = fetchEntries(month: month, year: year)
        for entry in entries {
            if let clockInDate = entry.clockInDateString(),
               let clockInDay = entry.clockInDayString(),
               let clockInTime = entry.roundedClockInTime(minutes: roundingMinutes),
               let clockOutTime = entry.roundedClockOutTime(minutes: roundingMinutes) {
                let breaks = entry.roundedCompletedBreaks(minutes: roundingMinutes)
                let row = columns.map { column -> String in
                    switch column {
                    case .date: clockInDate
                    case .day: clockInDay
                    case .startTime: clockInTime.shortTimeString
                    case .endTime: clockOutTime.shortTimeString
                    case .breakStart: formatTimes(breaks.map(\.start))
                    case .breakEnd: formatTimes(breaks.map(\.end))
                    case .breakTime: formatTimeInterval(entry.roundedBreakTime(minutes: roundingMinutes))
                    case .workingTime: formatTimeInterval(entry.roundedTimeWorked(minutes: roundingMinutes) ?? .zero)
                    case .remarks: Self.formatProjectTasks(entry.tasks ?? [])
                    }
                }
                csvContent += row.map { escapeCSV($0) }.joined(separator: ",") + "\n"
            }
        }

        do {
            try csvContent.write(to: exportURL, atomically: true, encoding: .utf8)
            return exportURL
        } catch {
            print("Error exporting CSV: \(error)")
            return nil
        }
    }

    func exportOvertimeToCSV(month: Int, year: Int) -> URL? {
        createExportsFolder()
        let filename = exportFilename(prefix: "OvertimeReport", extension: "csv", month: month, year: year)
        let exportURL = exportsFolderURL.appendingPathComponent(filename)

        var csvContent = ""

        let headers = [
            String(localized: "Header.Date"),
            String(localized: "Header.Day"),
            String(localized: "Header.WorkingTime"),
            String(localized: "Header.StandardHours"),
            String(localized: "Header.Overtime")
        ]
        csvContent += headers.map { escapeCSV($0) }.joined(separator: ",") + "\n"

        for session in workedSessions(fetchEntries(month: month, year: year)) {
            if let clockInDate = session.entry.clockInDateString(),
               let clockInDay = session.entry.clockInDayString() {
                let row = [
                    clockInDate,
                    clockInDay,
                    formatTimeInterval(session.timeWorked),
                    formatTimeInterval(session.hoursBeforeOvertime),
                    formatTimeInterval(session.overtime)
                ]
                csvContent += row.map { escapeCSV($0) }.joined(separator: ",") + "\n"
            }
        }

        do {
            try csvContent.write(to: exportURL, atomically: true, encoding: .utf8)
            return exportURL
        } catch {
            print("Error exporting CSV: \(error)")
            return nil
        }
    }

    // MARK: - Helper Functions

    func exportFilename(prefix: String, extension ext: String, month: Int, year: Int) -> String {
        let yearMonth = String(format: "%04d%02d", year, month)
        return "\(yearMonth)-\(prefix).\(ext)"
    }

    func createExportsFolder() {
        try? FileManager.default.createDirectory(at: exportsFolderURL, withIntermediateDirectories: true)
    }

    func escapeCSV(_ string: String) -> String {
        var result = string
        if result.contains("\"") || result.contains(",") || result.contains("\n") {
            result = result.replacingOccurrences(of: "\"", with: "\"\"")
            result = "\"\(result)\""
        }
        return result
    }

    func formatTimes(_ dates: [Date]) -> String {
        dates.map(\.shortTimeString).joined(separator: ", ")
    }

    func formatExcelTimes(_ dates: [Date]) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return dates.map { formatter.string(from: $0) }.joined(separator: ", ")
    }

    func formatTimeInterval(_ interval: TimeInterval) -> String {
        interval.hoursAndMinutes(.full)
    }

    static func formatProjectTasks(_ tasks: [ProjectTask]) -> String {
        guard !tasks.isEmpty else { return "" }

        return tasks.map { task in
            let projectName = task.project?.name ?? String(localized: "Tasks.Others")
            return "\(projectName): \(task.taskDescription)"
        }.joined(separator: "; ")
    }
}
