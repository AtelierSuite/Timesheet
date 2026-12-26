//
//  TimesheetExporter+PDF.swift
//  WorkingHour
//
//  Created by Assistant on 2026/07/16.
//

import Foundation
import UIKit

// MARK: - PDF Export

extension TimesheetExporter {

    private enum PDFLayout {
        static let pageSize = CGSize(width: 595.2, height: 841.8)
        static let margin = 40.0
        static let headerRowHeight = 26.0
        static let minimumRowHeight = 24.0
        static let cellPadding = 5.0
        static let minimumRemarksWidth = 100.0
        static let earningsLineHeight = 16.0
        static let earningsSummaryHeight = earningsLineHeight * 4 + 4.0

        static let headerColor = UIColor(red: 0.0, green: 0.27, blue: 0.38, alpha: 1.0)
        static let stripeColor = UIColor(red: 0.95, green: 0.95, blue: 0.97, alpha: 1.0)
        static let totalColor = UIColor(red: 0.90, green: 0.93, blue: 0.94, alpha: 1.0)

        static var contentWidth: Double {
            pageSize.width - margin * 2
        }

        static func fontSize(for columnCount: Int) -> Double {
            columnCount > 7 ? 9.0 : 10.0
        }

        static func columnWidths(for columns: [TimesheetColumn]) -> [Double] {
            let weights = columns.map(baseWeight(for:))
            if let remarksIndex = columns.firstIndex(of: .remarks) {
                let nonRemarksSum = weights.enumerated().reduce(0.0) { partial, item in
                    item.offset == remarksIndex ? partial : partial + item.element
                }
                let remaining = contentWidth - nonRemarksSum
                if remaining >= minimumRemarksWidth {
                    var result = weights
                    result[remarksIndex] = remaining
                    return result
                }
            }
            let totalWeight = weights.reduce(0.0, +)
            let scale = contentWidth / max(totalWeight, 1.0)
            return weights.map { $0 * scale }
        }

        private static func baseWeight(for column: TimesheetColumn) -> Double {
            switch column {
            case .date: 68.0
            case .day: 46.0
            case .startTime, .endTime, .breakStart, .breakEnd, .breakTime: 46.0
            case .workingTime: 68.0
            case .remarks: minimumRemarksWidth
            }
        }
    }

    func exportTimesheetToPDF(month: Int, year: Int) -> URL? {
        createExportsFolder()
        let filename = exportFilename(prefix: "Timesheet", extension: "pdf", month: month, year: year)
        let exportURL = exportsFolderURL.appendingPathComponent(filename)

        let entries = fetchEntries(month: month, year: year)
        let columns = options.activeColumns
        let columnWidths = PDFLayout.columnWidths(for: columns)
        let fontSize = PDFLayout.fontSize(for: columns.count)
        let renderer = UIGraphicsPDFRenderer(
            bounds: CGRect(origin: .zero, size: PDFLayout.pageSize)
        )

        do {
            try renderer.writePDF(to: exportURL) { context in
                var cursorY = beginPage(context, month: month, year: year)
                cursorY = drawTableHeader(
                    columns: columns,
                    columnWidths: columnWidths,
                    fontSize: fontSize,
                    at: cursorY
                )

                for entry in entries {
                    guard let row = pdfRow(for: entry, columns: columns) else { continue }
                    let rowHeight = rowHeight(for: row, columnWidths: columnWidths, fontSize: fontSize)
                    if cursorY + rowHeight > PDFLayout.pageSize.height - PDFLayout.margin {
                        cursorY = beginPage(context, month: month, year: year)
                        cursorY = drawTableHeader(
                            columns: columns,
                            columnWidths: columnWidths,
                            fontSize: fontSize,
                            at: cursorY
                        )
                    }
                    cursorY = drawRow(
                        row,
                        columnWidths: columnWidths,
                        fontSize: fontSize,
                        at: cursorY,
                        height: rowHeight
                    )
                }

                cursorY = drawTotalRow(
                    entries,
                    columns: columns,
                    columnWidths: columnWidths,
                    fontSize: fontSize,
                    at: cursorY,
                    in: context,
                    month: month,
                    year: year
                )
                if settingsManager.isEarningsTrackingEnabled {
                    cursorY += 24.0
                    if cursorY + PDFLayout.earningsSummaryHeight > PDFLayout.pageSize.height - PDFLayout.margin {
                        cursorY = beginPage(context, month: month, year: year)
                    }
                    drawEarningsSummary(entries, at: cursorY)
                }
            }
            return exportURL
        } catch {
            print("Error exporting PDF: \(error)")
            return nil
        }
    }

    // MARK: Page Scaffolding

    private func beginPage(_ context: UIGraphicsPDFRendererContext, month: Int, year: Int) -> Double {
        context.beginPage()

        let title = String(localized: "Export.Section.Timesheet")
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 20.0, weight: .bold),
            .foregroundColor: UIColor.black
        ]
        title.draw(
            at: CGPoint(x: PDFLayout.margin, y: PDFLayout.margin),
            withAttributes: titleAttributes
        )

        var components = DateComponents()
        components.year = year
        components.month = month
        let monthDate = Calendar.current.date(from: components) ?? .now
        let subtitle = monthDate.formatted(.dateTime.year().month(.wide))
        let subtitleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 13.0, weight: .regular),
            .foregroundColor: UIColor.darkGray
        ]
        subtitle.draw(
            at: CGPoint(x: PDFLayout.margin, y: PDFLayout.margin + 26.0),
            withAttributes: subtitleAttributes
        )

        return PDFLayout.margin + 56.0
    }

    private func drawTableHeader(
        columns: [TimesheetColumn],
        columnWidths: [Double],
        fontSize: Double,
        at cursorY: Double
    ) -> Double {
        let headers = columns.map(\.headerTitle)
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        let height = measuredRowHeight(
            for: headers,
            columnWidths: columnWidths,
            font: font,
            minimumHeight: PDFLayout.headerRowHeight
        )

        let rect = CGRect(
            x: PDFLayout.margin,
            y: cursorY,
            width: PDFLayout.contentWidth,
            height: height
        )
        PDFLayout.headerColor.setFill()
        UIBezierPath(rect: rect).fill()

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.white
        ]
        drawCells(headers, columnWidths: columnWidths, at: cursorY, height: height, attributes: attributes)
        return cursorY + height
    }

    // MARK: Rows

    private func pdfRow(for entry: ClockEntry, columns: [TimesheetColumn]) -> [String]? {
        guard let clockInDate = entry.clockInDateString(),
              let clockInDay = entry.clockInDayString(),
              let clockInTime = entry.roundedClockInTime(minutes: roundingMinutes),
              let clockOutTime = entry.roundedClockOutTime(minutes: roundingMinutes) else {
            return nil
        }
        let breaks = entry.roundedCompletedBreaks(minutes: roundingMinutes)
        return columns.map { column in
            switch column {
            case .date: clockInDate
            case .day: clockInDay
            case .startTime: clockInTime.shortTimeString
            case .endTime: clockOutTime.shortTimeString
            case .breakStart: formatTimes(breaks.map(\.start))
            case .breakEnd: formatTimes(breaks.map(\.end))
            case .breakTime: formatShortTimeInterval(entry.roundedBreakTime(minutes: roundingMinutes))
            case .workingTime: formatShortTimeInterval(entry.roundedTimeWorked(minutes: roundingMinutes) ?? .zero)
            case .remarks: formatProjectTasks(entry.tasks ?? [])
            }
        }
    }

    private func rowHeight(for row: [String], columnWidths: [Double], fontSize: Double) -> Double {
        measuredRowHeight(
            for: row,
            columnWidths: columnWidths,
            font: UIFont.systemFont(ofSize: fontSize),
            minimumHeight: PDFLayout.minimumRowHeight
        )
    }

    private func measuredRowHeight(
        for values: [String],
        columnWidths: [Double],
        font: UIFont,
        minimumHeight: Double
    ) -> Double {
        var maxHeight = minimumHeight
        for (index, value) in values.enumerated() where !value.isEmpty {
            let textWidth = max(1.0, columnWidths[index] - PDFLayout.cellPadding * 2)
            let bounding = (value as NSString).boundingRect(
                with: CGSize(width: textWidth, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin],
                attributes: [.font: font],
                context: nil
            )
            maxHeight = max(maxHeight, ceil(bounding.height) + PDFLayout.cellPadding * 2)
        }
        return maxHeight
    }

    private func drawRow(
        _ row: [String],
        columnWidths: [Double],
        fontSize: Double,
        at cursorY: Double,
        height: Double,
        stripe: Bool = true
    ) -> Double {
        let rect = CGRect(
            x: PDFLayout.margin,
            y: cursorY,
            width: PDFLayout.contentWidth,
            height: height
        )
        if stripe {
            PDFLayout.stripeColor.setFill()
        } else {
            PDFLayout.totalColor.setFill()
        }
        UIBezierPath(rect: rect).fill()

        UIColor.white.setFill()
        let innerRect = rect.insetBy(dx: 0.0, dy: 0.5)
        UIBezierPath(rect: innerRect).fill()

        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: fontSize),
            .foregroundColor: UIColor.black
        ]
        drawCells(row, columnWidths: columnWidths, at: cursorY, height: height, attributes: attributes)
        return cursorY + height
    }

    private func drawTotalRow(
        _ entries: [ClockEntry],
        columns: [TimesheetColumn],
        columnWidths: [Double],
        fontSize: Double,
        at cursorY: Double,
        in context: UIGraphicsPDFRendererContext,
        month: Int,
        year: Int
    ) -> Double {
        let totalColumn: Int
        let totalDuration: TimeInterval
        if let workingIndex = columns.firstIndex(of: .workingTime) {
            totalColumn = workingIndex
            totalDuration = entries.reduce(into: TimeInterval.zero) {
                $0 += ($1.roundedTimeWorked(minutes: roundingMinutes) ?? .zero)
            }
        } else if let breakIndex = columns.firstIndex(of: .breakTime) {
            totalColumn = breakIndex
            totalDuration = entries.reduce(into: TimeInterval.zero) {
                if $1.clockOutTime != nil {
                    $0 += $1.roundedBreakTime(minutes: roundingMinutes)
                }
            }
        } else {
            return cursorY
        }

        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        var row = Array(repeating: "", count: columns.count)
        row[0] = String(localized: "Header.Total")
        row[totalColumn] = formatShortTimeInterval(totalDuration)
        let rowHeight = measuredRowHeight(
            for: row,
            columnWidths: columnWidths,
            font: font,
            minimumHeight: PDFLayout.headerRowHeight
        )

        var cursorY = cursorY
        if cursorY + rowHeight > PDFLayout.pageSize.height - PDFLayout.margin {
            cursorY = beginPage(context, month: month, year: year)
        }

        let rect = CGRect(
            x: PDFLayout.margin,
            y: cursorY,
            width: PDFLayout.contentWidth,
            height: rowHeight
        )
        PDFLayout.totalColor.setFill()
        UIBezierPath(rect: rect).fill()

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.black
        ]
        drawCells(row, columnWidths: columnWidths, at: cursorY, height: rowHeight, attributes: attributes)
        return cursorY + rowHeight
    }

    /// Draws the estimated pay block below the table when earnings tracking
    /// is set up.
    private func drawEarningsSummary(_ entries: [ClockEntry], at cursorY: Double) {
        let summary = EarningsCalculator.summarize(
            entries,
            standardWorkingHours: settingsManager.standardWorkingHours,
            hourlyRate: settingsManager.hourlyRate,
            overtimeMultiplier: settingsManager.overtimeRateMultiplier,
            roundingMinutes: roundingMinutes
        )
        let currency = settingsManager.currencyCode

        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10.0),
            .foregroundColor: UIColor.darkGray
        ]
        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10.0, weight: .semibold),
            .foregroundColor: UIColor.black
        ]

        var lineY = cursorY
        let lines: [(String, String)] = [
            (String(localized: "Earnings.RegularPay"),
             summary.regularPay.formatted(.currency(code: currency))),
            (String(localized: "Earnings.OvertimePay"),
             summary.overtimePay.formatted(.currency(code: currency))),
            (String(localized: "Earnings.TotalPay"),
             summary.totalPay.formatted(.currency(code: currency)))
        ]
        for (label, value) in lines {
            label.draw(at: CGPoint(x: PDFLayout.margin, y: lineY), withAttributes: labelAttributes)
            let valueSize = (value as NSString).size(withAttributes: valueAttributes)
            value.draw(
                at: CGPoint(x: PDFLayout.margin + 200.0 - valueSize.width, y: lineY),
                withAttributes: valueAttributes
            )
            lineY += PDFLayout.earningsLineHeight
        }

        let disclaimer = String(localized: "Earnings.Estimate.Footer")
        disclaimer.draw(
            at: CGPoint(x: PDFLayout.margin, y: lineY + 4.0),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 8.0),
                .foregroundColor: UIColor.gray
            ]
        )
    }

    // MARK: Drawing Helpers

    private func drawCells(
        _ values: [String],
        columnWidths: [Double],
        at cursorY: Double,
        height: Double,
        attributes: [NSAttributedString.Key: Any]
    ) {
        var cellX = PDFLayout.margin
        for (index, value) in values.enumerated() {
            let width = columnWidths[index]
            let textRect = CGRect(
                x: cellX + PDFLayout.cellPadding,
                y: cursorY + PDFLayout.cellPadding,
                width: width - PDFLayout.cellPadding * 2,
                height: height - PDFLayout.cellPadding * 2
            )
            (value as NSString).draw(
                with: textRect,
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                attributes: attributes,
                context: nil
            )
            cellX += width
        }
    }

    private func formatShortTimeInterval(_ interval: TimeInterval) -> String {
        max(0, interval).hoursAndMinutes(.abbreviated)
    }
}
