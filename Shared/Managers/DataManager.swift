//
//  DataManager.swift
//  WorkingHour
//
//  Created by Assistant on 2026/02/07.
//
//

import Foundation
import SwiftData

@MainActor
final class DataManager {

    static let shared = DataManager()

    private var modelContext: ModelContext {
        SharedModelContainer.shared.container.mainContext
    }

    private init() {
    }

    // MARK: - Save Data

    func save() {
        do {
            try modelContext.save()
        } catch {
            print("Error saving data: \(error)")
        }
    }

    // MARK: - Debug Operations

    #if DEBUG
    func populateSampleData() {
        let calendar = Calendar.current
        let now = Date.now

        // Create today's ongoing entry (clock in only at 9am with random variation)
        var todayClockInComponents = calendar.dateComponents([.year, .month, .day], from: now)
        todayClockInComponents.hour = 9
        todayClockInComponents.minute = 0
        todayClockInComponents.second = 0

        if let baseTodayClockIn = calendar.date(from: todayClockInComponents) {
            let todayVariation = Int.random(in: -5...5)
            if let todayClockIn = calendar.date(byAdding: .minute, value: todayVariation, to: baseTodayClockIn) {
                let todayEntry = ClockEntry(todayClockIn)
                modelContext.insert(todayEntry)
            }
        }

        // Create sample data for the past 29 days (excluding today)
        for daysAgo in 1..<30 {
            guard let dayDate = calendar.date(byAdding: .day, value: -daysAgo, to: now) else { continue }

            // Skip weekends (Saturday = 7, Sunday = 1)
            let weekday = calendar.component(.weekday, from: dayDate)
            if weekday == 1 || weekday == 7 { continue }

            let clockInVariation = Int.random(in: -10...15)
            let clockOutVariation = Int.random(in: -5...85)

            var clockInComponents = calendar.dateComponents([.year, .month, .day], from: dayDate)
            clockInComponents.hour = 9
            clockInComponents.minute = 0
            clockInComponents.second = 0

            guard let baseClockInTime = calendar.date(from: clockInComponents),
                  let clockInTime = calendar.date(
                    byAdding: .minute,
                    value: clockInVariation, to: baseClockInTime
                  ) else { continue }

            let entry = ClockEntry(clockInTime)

            var clockOutComponents = calendar.dateComponents([.year, .month, .day], from: dayDate)
            clockOutComponents.hour = 18
            clockOutComponents.minute = 0
            clockOutComponents.second = 0

            if let baseClockOutTime = calendar.date(from: clockOutComponents),
               let clockOutTime = calendar.date(byAdding: .minute, value: clockOutVariation, to: baseClockOutTime) {
                entry.clockOutTime = clockOutTime

                var breakStartComponents = calendar.dateComponents([.year, .month, .day], from: dayDate)
                breakStartComponents.hour = 12
                breakStartComponents.minute = 0
                breakStartComponents.second = 0

                if let breakStart = calendar.date(from: breakStartComponents),
                   let breakEnd = calendar.date(byAdding: .hour, value: 1, to: breakStart) {
                    let sampleBreak = Break(start: breakStart, end: breakEnd)
                    sampleBreak.clockEntry = entry
                    modelContext.insert(sampleBreak)
                }

                modelContext.insert(entry)
            }
        }

        save()
    }

    func clearAllData() {
        for entry in (try? modelContext.fetch(FetchDescriptor<ClockEntry>())) ?? [] {
            modelContext.delete(entry)
        }

        for project in (try? modelContext.fetch(FetchDescriptor<Project>())) ?? [] {
            modelContext.delete(project)
        }

        // Delete all tasks (in case any orphaned)
        for task in (try? modelContext.fetch(FetchDescriptor<ProjectTask>())) ?? [] {
            modelContext.delete(task)
        }

        save()
    }
    #endif
}
