import Foundation
import SwiftData
import Testing
@testable import Working_Hour

@MainActor
@Suite(.serialized)
struct OvertimeTests {
    private let container: ModelContainer
    private let settings: SettingsManager

    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try ModelContainer(
            for: ClockEntry.self, Break.self, Project.self, ProjectTask.self, Workplace.self, BreakWindow.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let suiteName = "OvertimeTests"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        settings = SettingsManager(defaults: defaults)
    }

    private func date(day: Int, hour: Int, minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: 2001, month: 3, day: day, hour: hour, minute: minute))!
    }

    @discardableResult
    private func addSession(from start: Date, hours: Double?) -> ClockEntry {
        let entry = ClockEntry(start)
        entry.clockOutTime = hours.map { start.addingTimeInterval($0 * 3600) }
        context.insert(entry)
        return entry
    }

    private func overtimeHours(_ entries: [ClockEntry], basis: OvertimeBasis, rounding: Int = 0) -> [Double] {
        EarningsCalculator.sessions(
            entries, standardWorkingHours: 8 * 3600, overtimeBasis: basis, roundingMinutes: rounding
        ).map { $0.overtime / 3600 }
    }

    @Test func countsPerSessionUntilChanged() {
        #expect(settings.overtimeBasis == .session)
        settings.overtimeBasis = .day
        #expect(settings.overtimeBasis == .day)
    }

    @Test func splitShiftOnlyEarnsOvertimePerDay() {
        let morning = addSession(from: date(day: 5, hour: 6), hours: 6)
        let evening = addSession(from: date(day: 5, hour: 14), hours: 6)
        #expect(overtimeHours([morning, evening], basis: .session) == [0, 0])
        #expect(overtimeHours([evening, morning], basis: .day) == [0, 4])
    }

    @Test func oneSessionPerDayIsTheSameEitherWay() {
        let entries = [addSession(from: date(day: 5, hour: 9), hours: 10), addSession(from: date(day: 6, hour: 9), hours: 7)]
        #expect(overtimeHours(entries, basis: .session) == [2, 0])
        #expect(overtimeHours(entries, basis: .day) == [2, 0])
    }

    @Test func overnightSessionCountsTowardsTheDayItStarted() {
        let entries = [
            addSession(from: date(day: 5, hour: 9), hours: 5),
            addSession(from: date(day: 5, hour: 20), hours: 8),
            addSession(from: date(day: 6, hour: 9), hours: 8)
        ]
        #expect(overtimeHours(entries, basis: .day) == [0, 5, 0])
    }

    @Test func breaksAndRoundingApplyBeforeOvertime() {
        let first = addSession(from: date(day: 5, hour: 6, minute: 4), hours: 6)
        let second = addSession(from: date(day: 5, hour: 14), hours: 6)
        let lunch = Break(start: date(day: 5, hour: 15))
        lunch.end = date(day: 5, hour: 16)
        context.insert(lunch)
        second.breakTimes = [lunch]
        #expect(overtimeHours([first, second], basis: .day, rounding: 15) == [0, 3])
    }

    @Test func summaryPaysOvertimePerDay() {
        let entries = [addSession(from: date(day: 5, hour: 6), hours: 6), addSession(from: date(day: 5, hour: 14), hours: 6)]
        func totalPay(_ basis: OvertimeBasis) -> Double {
            EarningsCalculator.summarize(
                entries, standardWorkingHours: 8 * 3600, overtimeBasis: basis,
                hourlyRate: 10, overtimeMultiplier: 1.5, roundingMinutes: 0
            ).totalPay
        }
        #expect(totalPay(.session) == 120)
        #expect(totalPay(.day) == 140)
    }

    @Test func activeSessionUsesWhatIsLeftOfTheDay() {
        addSession(from: date(day: 4, hour: 9), hours: 5)
        addSession(from: date(day: 5, hour: 6), hours: 6)
        let active = addSession(from: date(day: 5, hour: 14), hours: nil)
        #expect(active.hoursBeforeOvertime(settings: settings) == 8 * 3600)
        settings.overtimeBasis = .day
        #expect(active.hoursBeforeOvertime(settings: settings) == 2 * 3600)
        addSession(from: date(day: 5, hour: 1), hours: 4)
        #expect(active.hoursBeforeOvertime(settings: settings) == 0)
    }

    @Test(arguments: [OvertimeBasis.session, .day])
    func overtimeCSVFollowsTheSetting(basis: OvertimeBasis) throws {
        addSession(from: date(day: 5, hour: 6), hours: 6)
        addSession(from: date(day: 5, hour: 14), hours: 6)
        settings.overtimeBasis = basis
        let exporter = TimesheetExporter(modelContext: context, settingsManager: settings)
        let url = try #require(exporter.export(.overtimeCSV, month: 3, year: 2001))
        defer { try? FileManager.default.removeItem(at: url) }
        let rows = try String(contentsOf: url, encoding: .utf8).split(separator: "\n").dropFirst()
        let expected: TimeInterval = basis == .day ? 4 * 3600 : 0
        #expect(rows.count == 2)
        #expect(rows.last?.hasSuffix(exporter.escapeCSV(expected.hoursAndMinutes(.full))) == true)
    }

    @Test func monthIncludesItsFinalSecond() {
        let monthEnd = date(day: 32, hour: 0)
        let last = addSession(from: monthEnd.addingTimeInterval(-0.5), hours: 1)
        addSession(from: monthEnd, hours: 1)
        let entries = WorkSessionStore.entries(in: WorkSessionStore.month(3, year: 2001), context: context)
        #expect(entries.map(\.id) == [last.id])
    }

    @Test func negativeDurationsReadAsZero() {
        #expect(TimeInterval(-5400).hoursAndMinutes(.full) == TimeInterval.zero.hoursAndMinutes(.full))
    }
}
