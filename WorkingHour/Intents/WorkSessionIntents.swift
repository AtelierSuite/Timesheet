//
//  WorkSessionIntents.swift
//  WorkingHour
//
//  Created by Assistant on 2026/12/10.
//

import AppIntents
import Foundation

enum TimesheetIntentError: Error, CustomLocalizedStringResourceConvertible {
    case sessionNotFound
    case endBeforeStart
    case exportFailed
    case notClockedIn
    case alreadyOnBreak
    case notOnBreak
    case sessionTooLong
    case breaksOutsideSession
    case timeInFuture
    case nothingToChange
    case noSessionsInMonth(String)
    case overtimePDFUnavailable

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .sessionNotFound: "Intent.Error.SessionNotFound"
        case .endBeforeStart: "Intent.Error.EndBeforeStart"
        case .exportFailed: "Intent.Error.ExportFailed"
        case .notClockedIn: "Intent.Error.NotClockedIn"
        case .alreadyOnBreak: "Intent.Error.AlreadyOnBreak"
        case .notOnBreak: "Intent.Error.NotOnBreak"
        case .sessionTooLong: "Intent.Error.SessionTooLong"
        case .breaksOutsideSession: "Intent.Error.BreaksOutsideSession"
        case .timeInFuture: "Intent.Error.TimeInFuture"
        case .nothingToChange: "Intent.Error.NothingToChange"
        case .noSessionsInMonth(let month): "Intent.Error.NoSessionsInMonth \(month)"
        case .overtimePDFUnavailable: "Intent.Error.OvertimePDFUnavailable"
        }
    }
}

@available(iOS 27.3, *)
enum WorkPeriod: String, AppEnum {
    case today
    case yesterday
    case thisWeek
    case lastWeek
    case thisMonth
    case lastMonth

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Intent.Period.Type"
    static var caseDisplayRepresentations: [WorkPeriod: DisplayRepresentation] = [
        .today: "Intent.Period.Today",
        .yesterday: "Intent.Period.Yesterday",
        .thisWeek: "Intent.Period.ThisWeek",
        .lastWeek: "Intent.Period.LastWeek",
        .thisMonth: "Intent.Period.ThisMonth",
        .lastMonth: "Intent.Period.LastMonth"
    ]

    var localizedName: String {
        String(localized: Self.caseDisplayRepresentations[self]?.title ?? "")
    }

    func interval(relativeTo now: Date = .now, calendar: Calendar = .current) -> DateInterval {
        let fallback = DateInterval(start: calendar.startOfDay(for: now), duration: 86400)
        switch self {
        case .today:
            return calendar.dateInterval(of: .day, for: now) ?? fallback
        case .yesterday:
            let date = calendar.date(byAdding: .day, value: -1, to: now) ?? now
            return calendar.dateInterval(of: .day, for: date) ?? fallback
        case .thisWeek:
            return calendar.dateInterval(of: .weekOfYear, for: now) ?? fallback
        case .lastWeek:
            let date = calendar.date(byAdding: .weekOfYear, value: -1, to: now) ?? now
            return calendar.dateInterval(of: .weekOfYear, for: date) ?? fallback
        case .thisMonth:
            return calendar.dateInterval(of: .month, for: now) ?? fallback
        case .lastMonth:
            let date = calendar.date(byAdding: .month, value: -1, to: now) ?? now
            return calendar.dateInterval(of: .month, for: date) ?? fallback
        }
    }
}

@available(iOS 27.3, *)
@AppIntent(.tool)
struct GetWorkedHoursIntent {
    static var title: LocalizedStringResource = "Intent.WorkedHours.Title"
    static var description = IntentDescription(
        "Intent.WorkedHours.Description",
        searchKeywords: ["Intent.Keyword.Hours", "Intent.Keyword.Overtime", "Intent.Keyword.Total"]
    )
    static var openAppWhenRun: Bool = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.Period.Type", description: "Intent.WorkedHours.Period.Description", default: .thisWeek)
    var period: WorkPeriod

    @Parameter(title: "Intent.Export.Report.Month", description: "Intent.WorkedHours.Month.Description")
    var month: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Intent.WorkedHours.ParameterSummary \(\.$period)") {
            \.$month
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        let interval: DateInterval
        let periodName: String
        if let month, let monthInterval = Calendar.current.dateInterval(of: .month, for: month) {
            interval = monthInterval
            periodName = month.formatted(.dateTime.month(.wide).year())
        } else {
            interval = period.interval()
            periodName = period.localizedName
        }
        let entries = WorkSessionStore.entries(in: interval)
        let total = entries.reduce(0) { $0 + WorkSessionStore.worked($1) }
        let durationText = WorkSessionStore.durationText(total)
        let dialog: IntentDialog = if entries.contains(where: { $0.clockOutTime == nil }) {
            "Intent.WorkedHours.ResultInProgress \(periodName) \(durationText) \(entries.count)"
        } else {
            "Intent.WorkedHours.Result \(periodName) \(durationText) \(entries.count)"
        }
        return .result(value: WorkSessionStore.hours(total), dialog: dialog)
    }
}

@available(iOS 27.3, *)
@AppIntent(.tool)
struct GetWorkSessionsIntent {
    static var title: LocalizedStringResource = "Intent.GetSessions.Title"
    static var description = IntentDescription(
        "Intent.GetSessions.Description",
        searchKeywords: ["Intent.Keyword.Timesheet", "Intent.Keyword.Shifts", "Intent.Keyword.History"]
    )
    static var openAppWhenRun: Bool = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.GetSessions.StartDate", description: "Intent.GetSessions.StartDate.Description")
    var startDate: Date

    @Parameter(title: "Intent.GetSessions.EndDate", description: "Intent.GetSessions.EndDate.Description")
    var endDate: Date

    static var parameterSummary: some ParameterSummary {
        Summary("Intent.GetSessions.ParameterSummary \(\.$startDate) \(\.$endDate)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[WorkSessionEntity]> & ProvidesDialog {
        let calendar = Calendar.current
        let lower = calendar.startOfDay(for: min(startDate, endDate))
        let upperDay = calendar.startOfDay(for: max(startDate, endDate))
        let upper = calendar.date(byAdding: .day, value: 1, to: upperDay) ?? upperDay
        let entries = WorkSessionStore.entries(in: DateInterval(start: lower, end: upper))
        let sessions = entries.compactMap(WorkSessionEntity.init)
        let total = entries.reduce(0) { $0 + WorkSessionStore.worked($1) }
        let durationText = WorkSessionStore.durationText(total)
        let dialog: IntentDialog = if entries.contains(where: { $0.clockOutTime == nil }) {
            "Intent.GetSessions.ResultInProgress \(sessions.count) \(durationText)"
        } else {
            "Intent.GetSessions.Result \(sessions.count) \(durationText)"
        }
        return .result(value: sessions, dialog: dialog)
    }
}

@available(iOS 27.3, *)
@AppIntent(.tool)
struct EditWorkSessionIntent {
    static var title: LocalizedStringResource = "Intent.EditSession.Title"
    static var description = IntentDescription(
        "Intent.EditSession.Description",
        searchKeywords: ["Intent.Keyword.Fix", "Intent.Keyword.Correct", "Intent.Keyword.Change"]
    )
    static var openAppWhenRun: Bool = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: "Intent.WorkSession.Type", description: "Intent.EditSession.Session.Description")
    var session: WorkSessionEntity

    @Parameter(title: "Intent.WorkSession.ClockIn", description: "Intent.EditSession.ClockIn.Description")
    var clockIn: Date?

    @Parameter(title: "Intent.WorkSession.ClockOut", description: "Intent.EditSession.ClockOut.Description")
    var clockOut: Date?

    static let maximumSessionLength: TimeInterval = 24 * 3600

    static func hasBreaksOutside(_ entry: ClockEntry, clockIn: Date, clockOut: Date?) -> Bool {
        (entry.breakTimes ?? []).contains { breakTime in
            if breakTime.start < clockIn { return true }
            guard let clockOut else { return false }
            return breakTime.start >= clockOut || (breakTime.end ?? breakTime.start) > clockOut
        }
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Intent.EditSession.ParameterSummary \(\.$session)") {
            \.$clockIn
            \.$clockOut
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<WorkSessionEntity> & ProvidesDialog {
        guard let entry = WorkSessionStore.entry(id: session.id),
              let currentClockIn = entry.clockInTime else {
            throw TimesheetIntentError.sessionNotFound
        }
        let newClockIn = clockIn ?? currentClockIn
        let newClockOut = clockOut ?? entry.clockOutTime
        if newClockIn == currentClockIn && newClockOut == entry.clockOutTime {
            throw TimesheetIntentError.nothingToChange
        }
        let latestAllowed = Date.now.addingTimeInterval(60)
        if newClockIn > latestAllowed || (newClockOut ?? .distantPast) > latestAllowed {
            throw TimesheetIntentError.timeInFuture
        }
        if let newClockOut, newClockOut <= newClockIn {
            throw TimesheetIntentError.endBeforeStart
        }
        if let newClockOut, newClockOut.timeIntervalSince(newClockIn) > Self.maximumSessionLength {
            throw TimesheetIntentError.sessionTooLong
        }
        if Self.hasBreaksOutside(entry, clockIn: newClockIn, clockOut: newClockOut) {
            throw TimesheetIntentError.breaksOutsideSession
        }

        let start = newClockIn.formatted(date: .abbreviated, time: .shortened)
        let end = newClockOut?.formatted(date: .abbreviated, time: .shortened)
            ?? String(localized: "Intent.WorkSession.Ongoing")
        try await requestConfirmation(actionName: .set, dialog: "Intent.EditSession.Confirm \(start) \(end)")

        let isRunningSession = ClockService.shared.activeEntry()?.id == entry.id
        entry.clockInTime = newClockIn
        if isRunningSession, let newClockOut {
            await ClockService.shared
                .clockOut(at: newClockOut, source: .intent, dismissActivityImmediately: false)?.value
        } else {
            if entry.clockOutTime == nil, let newClockOut {
                for openBreak in (entry.breakTimes ?? []) where openBreak.end == nil {
                    openBreak.end = max(newClockOut, openBreak.start)
                }
                entry.isOnBreak = false
            }
            entry.clockOutTime = newClockOut
            DataManager.shared.updateClockEntry(entry)
            if isRunningSession, let sessionData = entry.toWorkSessionData() {
                await LiveActivities.updateActivity(with: sessionData)
            }
        }

        guard let updated = WorkSessionEntity(entry) else { throw TimesheetIntentError.sessionNotFound }
        return .result(value: updated, dialog: "Intent.EditSession.Result \(start) \(end)")
    }
}
