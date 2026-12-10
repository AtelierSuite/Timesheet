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

    @Property(title: "Intent.Export.Report.Filename", description: "Intent.Export.Report.Filename.Description")
    var filename: String

    @Property(title: "Intent.Export.Report.Month", description: "Intent.Export.Report.Month.Description")
    var month: Date

    var format: ReportFormat
    var fileURL: URL

    init() {
        format = .excel
        fileURL = URL(filePath: "/")
        filename = ""
        month = .now
    }

    init(fileURL: URL, month: Date, format: ReportFormat) {
        self.format = format
        self.fileURL = fileURL
        filename = fileURL.lastPathComponent
        self.month = month
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(filename)",
            subtitle: "\(month.formatted(.dateTime.month(.wide).year()))",
            image: .init(systemName: "tablecells")
        )
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: UTType(importedAs: "org.openxmlformats.spreadsheetml.sheet")) {
            SentTransferredFile($0.fileURL)
        }
        .exportingCondition { $0.format == .excel }
        FileRepresentation(exportedContentType: .commaSeparatedText) {
            SentTransferredFile($0.fileURL)
        }
        .exportingCondition { $0.format == .csv }
        FileRepresentation(exportedContentType: .pdf) {
            SentTransferredFile($0.fileURL)
        }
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
        let resolvedFormat: ReportFormat = (kind == .overtime && format == .pdf) ? .excel : format

        let exporter = TimesheetExporter(
            modelContext: WorkSessionStore.modelContext,
            settingsManager: SettingsManager.shared
        )
        guard let url = exporter.export(exportFormat, month: monthNumber, year: year) else {
            throw TimesheetIntentError.exportFailed
        }

        let report = TimesheetReportEntity(fileURL: url, month: date, format: resolvedFormat)
        let monthText = date.formatted(.dateTime.month(.wide).year())
        return .result(value: report, dialog: "Intent.Export.Result \(monthText)")
    }
}
