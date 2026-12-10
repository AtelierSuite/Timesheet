//
//  ExportReportIntent.swift
//  WorkingHour
//
//  Created by Assistant on 2026/12/10.
//

import AppIntents
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

@available(iOS 27.3, *)
enum ReportFormat: String, AppEnum {
    case excel
    case csv
    case pdf

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Intent.Export.Format"
    static var caseDisplayRepresentations: [ReportFormat: DisplayRepresentation] = [
        .excel: "Intent.Export.Format.Excel",
        .csv: "Intent.Export.Format.CSV",
        .pdf: "Intent.Export.Format.PDF"
    ]

    var contentType: UTType {
        switch self {
        case .excel: UTType(importedAs: "org.openxmlformats.spreadsheetml.sheet")
        case .csv: .commaSeparatedText
        case .pdf: .pdf
        }
    }
}

@available(iOS 27.3, *)
enum ReportKind: String, AppEnum {
    case timesheet
    case overtime

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Intent.Export.Kind"
    static var caseDisplayRepresentations: [ReportKind: DisplayRepresentation] = [
        .timesheet: "Intent.Export.Kind.Timesheet",
        .overtime: "Intent.Export.Kind.Overtime"
    ]
}

@available(iOS 27.3, *)
struct TimesheetReportEntity: TransientAppEntity, Transferable {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Intent.Export.Report")

    @Property(title: "Intent.Export.Report.File", description: "Intent.Export.Report.File.Description")
    var file: IntentFile

    @Property(title: "Intent.Export.Report.Month", description: "Intent.Export.Report.Month.Description")
    var month: Date

    @Property(title: "Intent.Export.Format", description: "Intent.Export.Report.Format.Description")
    var format: ReportFormat

    init() {
        file = IntentFile(data: Data(), filename: "")
        month = .now
        format = .excel
    }

    init(file: IntentFile, month: Date, format: ReportFormat) {
        self.file = file
        self.month = month
        self.format = format
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(file.filename)",
            subtitle: "\(month.formatted(.dateTime.month(.wide).year()))",
            image: .init(systemName: "tablecells")
        )
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: UTType(importedAs: "org.openxmlformats.spreadsheetml.sheet")) {
            $0.file.data
        }
        .suggestedFileName { $0.file.filename }
        .exportingCondition { $0.format == .excel }
        DataRepresentation(exportedContentType: .commaSeparatedText) {
            $0.file.data
        }
        .suggestedFileName { $0.file.filename }
        .exportingCondition { $0.format == .csv }
        DataRepresentation(exportedContentType: .pdf) {
            $0.file.data
        }
        .suggestedFileName { $0.file.filename }
        .exportingCondition { $0.format == .pdf }
    }
}

@available(iOS 27.3, *)
@AppIntent(.tool)
struct ExportReportIntent {
    static var title: LocalizedStringResource = "Intent.Export.Title"
    static var description = IntentDescription(
        "Intent.Export.Description",
        searchKeywords: ["Intent.Keyword.Spreadsheet", "Intent.Keyword.Submit", "Intent.Keyword.Email"]
    )
    static var openAppWhenRun: Bool = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.Export.Report.Month", description: "Intent.Export.Month.Description")
    var month: Date?

    @Parameter(title: "Intent.Export.Format", description: "Intent.Export.Format.Description", default: .excel)
    var format: ReportFormat

    @Parameter(title: "Intent.Export.Kind", description: "Intent.Export.Kind.Description", default: .timesheet)
    var kind: ReportKind

    static var parameterSummary: some ParameterSummary {
        Summary("Intent.Export.ParameterSummary \(\.$kind) \(\.$month) \(\.$format)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<TimesheetReportEntity> & ProvidesDialog {
        if kind == .overtime && format == .pdf {
            throw TimesheetIntentError.overtimePDFUnavailable
        }
        let date = month ?? .now
        let components = Calendar.current.dateComponents([.year, .month], from: date)
        guard let monthNumber = components.month, let year = components.year else {
            throw TimesheetIntentError.exportFailed
        }

        let exportFormat: TimesheetExportFormat = switch (kind, format) {
        case (.timesheet, .excel): .timesheetExcel
        case (.timesheet, .csv): .timesheetCSV
        case (.timesheet, .pdf): .timesheetPDF
        case (.overtime, .csv): .overtimeCSV
        case (.overtime, _): .overtimeExcel
        }

        let monthText = date.formatted(.dateTime.month(.wide).year())
        let exporter = TimesheetExporter(
            modelContext: WorkSessionStore.modelContext,
            settingsManager: SettingsManager.shared
        )
        guard exporter.fetchEntries(month: monthNumber, year: year).contains(where: { $0.clockOutTime != nil }) else {
            throw TimesheetIntentError.noSessionsInMonth(monthText)
        }
        guard let url = exporter.export(exportFormat, month: monthNumber, year: year) else {
            throw TimesheetIntentError.exportFailed
        }

        let data = try Data(contentsOf: url)
        let file = IntentFile(data: data, filename: url.lastPathComponent, type: format.contentType)
        let report = TimesheetReportEntity(file: file, month: date, format: format)
        return .result(value: report, dialog: "Intent.Export.Result \(monthText)")
    }
}
