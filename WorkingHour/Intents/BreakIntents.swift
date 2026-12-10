//
//  BreakIntents.swift
//  WorkingHour
//
//  Created by Assistant on 2026/12/10.
//

import AppIntents
import Foundation

@available(iOS 27.3, *)
extension QuickClockInIntent: ToolIntent {}

@available(iOS 27.3, *)
extension QuickClockOutIntent: ToolIntent {}

@available(iOS 27.3, *)
@AppIntent(.tool)
struct StartBreakNowIntent {
    static var title: LocalizedStringResource = "TimeClock.Break.Start"
    static var description = IntentDescription(
        "Intent.StartBreak.Description",
        searchKeywords: ["Intent.Keyword.Lunch", "Intent.Keyword.Pause"]
    )
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<WorkSessionEntity> & ProvidesDialog {
        guard let entry = ClockService.shared.activeEntry() else {
            throw TimesheetIntentError.notClockedIn
        }
        guard !entry.isOnBreak else {
            throw TimesheetIntentError.alreadyOnBreak
        }
        await ClockService.shared.startBreak(source: .intent)?.value
        guard let session = WorkSessionEntity(entry) else { throw TimesheetIntentError.sessionNotFound }
        return .result(value: session, dialog: "Intent.StartBreak.Result")
    }
}

@available(iOS 27.3, *)
@AppIntent(.tool)
struct EndBreakNowIntent {
    static var title: LocalizedStringResource = "TimeClock.Break.End"
    static var description = IntentDescription(
        "Intent.EndBreak.Description",
        searchKeywords: ["Intent.Keyword.BackToWork", "Intent.Keyword.Resume"]
    )
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<WorkSessionEntity> & ProvidesDialog {
        guard let entry = ClockService.shared.activeEntry() else {
            throw TimesheetIntentError.notClockedIn
        }
        guard entry.isOnBreak else {
            throw TimesheetIntentError.notOnBreak
        }
        await ClockService.shared.endBreak(source: .intent)?.value
        guard let session = WorkSessionEntity(entry) else { throw TimesheetIntentError.sessionNotFound }
        return .result(value: session, dialog: "Intent.EndBreak.Result")
    }
}
