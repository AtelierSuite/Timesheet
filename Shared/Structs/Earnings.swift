//
//  Earnings.swift
//  WorkingHour
//
//  Created by Assistant on 2026/07/16.
//

import Foundation
import SwiftData

// MARK: - Time Rounding

extension Date {
    /// Rounds the date to the nearest interval of `minutes`, or returns the
    /// date unchanged when `minutes` is 0.
    func rounded(toNearestMinutes minutes: Int) -> Date {
        guard minutes > 0 else { return self }
        let interval = TimeInterval(minutes * 60)
        let rounded = (timeIntervalSinceReferenceDate / interval).rounded() * interval
        return Date(timeIntervalSinceReferenceDate: rounded)
    }
}

extension ClockEntry {
    /// Clock-in time rounded to the nearest interval. Stored times are never
    /// modified; rounding only applies to exports and earnings calculations.
    func roundedClockInTime(minutes: Int) -> Date? {
        clockInTime?.rounded(toNearestMinutes: minutes)
    }

    /// Clock-out time rounded to the nearest interval.
    func roundedClockOutTime(minutes: Int) -> Date? {
        clockOutTime?.rounded(toNearestMinutes: minutes)
    }

    func roundedCompletedBreaks(minutes: Int) -> [(start: Date, end: Date)] {
        (breakTimes ?? [])
            .compactMap { breakTime -> (start: Date, end: Date)? in
                guard let end = breakTime.end else { return nil }
                let roundedStart = breakTime.start.rounded(toNearestMinutes: minutes)
                let roundedEnd = end.rounded(toNearestMinutes: minutes)
                return (roundedStart, max(roundedStart, roundedEnd))
            }
            .sorted { $0.start < $1.start }
    }

    /// Total break time with each break's start and end rounded to the
    /// nearest interval.
    func roundedBreakTime(minutes: Int) -> TimeInterval {
        (breakTimes ?? []).reduce(into: .zero) { partialResult, breakTime in
            if let end = breakTime.end {
                let roundedStart = breakTime.start.rounded(toNearestMinutes: minutes)
                let roundedEnd = end.rounded(toNearestMinutes: minutes)
                partialResult += max(0, roundedEnd.timeIntervalSince(roundedStart))
            }
        }
    }

    /// Time worked with punches rounded to the nearest interval.
    func roundedTimeWorked(minutes: Int) -> TimeInterval? {
        guard let clockIn = roundedClockInTime(minutes: minutes),
              let clockOut = roundedClockOutTime(minutes: minutes) else {
            return nil
        }
        return max(0, clockOut.timeIntervalSince(clockIn) - roundedBreakTime(minutes: minutes))
    }

    /// Hours this session can run before overtime starts. When overtime is counted
    /// per day, sessions that started earlier the same day have already used some up.
    @MainActor
    func hoursBeforeOvertime(settings: SettingsManager? = nil) -> TimeInterval {
        let settings = settings ?? .shared
        let standardWorkingHours = settings.standardWorkingHours
        guard settings.overtimeBasis == .day, let clockInTime, let modelContext else {
            return standardWorkingHours
        }
        let startOfDay = Calendar.current.startOfDay(for: clockInTime)
        let descriptor = FetchDescriptor<ClockEntry>(
            predicate: #Predicate<ClockEntry> { entry in
                if let otherClockInTime = entry.clockInTime {
                    otherClockInTime >= startOfDay && otherClockInTime < clockInTime
                } else {
                    false
                }
            }
        )
        let earlierEntries = (try? modelContext.fetch(descriptor)) ?? []
        let earlierTimeWorked = earlierEntries.reduce(into: TimeInterval.zero) {
            $0 += $1.roundedTimeWorked(minutes: settings.timeRoundingMinutes) ?? .zero
        }
        return max(0, standardWorkingHours - earlierTimeWorked)
    }
}

// MARK: - Earnings

enum OvertimeBasis: String {
    case session
    case day
}

/// A completed session split into regular time and overtime.
struct WorkedSession {
    let entry: ClockEntry
    let timeWorked: TimeInterval
    let hoursBeforeOvertime: TimeInterval

    var overtime: TimeInterval {
        max(0, timeWorked - hoursBeforeOvertime)
    }

    var regularTime: TimeInterval {
        timeWorked - overtime
    }
}

/// Aggregated working time and estimated pay for a set of clock entries.
struct EarningsSummary {
    var regularTime: TimeInterval = .zero
    var overtime: TimeInterval = .zero
    var daysWorked: Int = 0
    var regularPay: Double = .zero
    var overtimePay: Double = .zero

    var totalTime: TimeInterval {
        regularTime + overtime
    }

    var totalPay: Double {
        regularPay + overtimePay
    }

    var averageTimePerDay: TimeInterval {
        daysWorked > 0 ? totalTime / Double(daysWorked) : .zero
    }
}

enum EarningsCalculator {
    /// Completed sessions in clock-in order. A session belongs to the day it started on.
    static func sessions(
        _ entries: [ClockEntry],
        standardWorkingHours: TimeInterval,
        overtimeBasis: OvertimeBasis,
        roundingMinutes: Int
    ) -> [WorkedSession] {
        var timeWorkedByDay: [Date: TimeInterval] = [:]
        return entries
            .sorted { ($0.clockInTime ?? .distantPast) < ($1.clockInTime ?? .distantPast) }
            .compactMap { entry in
                guard let clockInTime = entry.clockInTime,
                      let timeWorked = entry.roundedTimeWorked(minutes: roundingMinutes) else { return nil }
                let day = Calendar.current.startOfDay(for: clockInTime)
                let earlierTimeWorked = overtimeBasis == .day ? timeWorkedByDay[day, default: 0] : 0
                timeWorkedByDay[day, default: 0] += timeWorked
                return WorkedSession(
                    entry: entry,
                    timeWorked: timeWorked,
                    hoursBeforeOvertime: max(0, standardWorkingHours - earlierTimeWorked)
                )
            }
    }

    /// Summarizes completed entries into worked/overtime hours and estimated
    /// pay. Regular hours are paid at `hourlyRate`; hours beyond
    /// `standardWorkingHours` per session or day at `hourlyRate * overtimeMultiplier`.
    static func summarize(
        _ entries: [ClockEntry],
        standardWorkingHours: TimeInterval,
        overtimeBasis: OvertimeBasis,
        hourlyRate: Double,
        overtimeMultiplier: Double,
        roundingMinutes: Int
    ) -> EarningsSummary {
        var summary = EarningsSummary()
        var days: Set<Date> = []
        let sessions = sessions(
            entries,
            standardWorkingHours: standardWorkingHours,
            overtimeBasis: overtimeBasis,
            roundingMinutes: roundingMinutes
        )
        for session in sessions {
            summary.regularTime += session.regularTime
            summary.overtime += session.overtime
            if let clockInTime = session.entry.clockInTime {
                days.insert(Calendar.current.startOfDay(for: clockInTime))
            }
        }
        summary.daysWorked = days.count
        summary.regularPay = summary.regularTime / 3600 * hourlyRate
        summary.overtimePay = summary.overtime / 3600 * hourlyRate * overtimeMultiplier
        return summary
    }
}
