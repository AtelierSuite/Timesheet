//
//  WorkSessionEntity.swift
//  WorkingHour
//
//  Created by Assistant on 2026/12/10.
//

import AppIntents
import CoreSpotlight
import Foundation
import SwiftData

@available(iOS 27.3, *)
struct WorkSessionEntity: IndexedEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Intent.WorkSession.Type")
    static var defaultQuery = WorkSessionQuery()
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresAuthentication }

    var id: String

    @Property(title: "Intent.WorkSession.ClockIn", description: "Intent.WorkSession.ClockIn.Description")
    var clockIn: Date

    @Property(title: "Intent.WorkSession.ClockOut", description: "Intent.WorkSession.ClockOut.Description")
    var clockOut: Date?

    @Property(title: "Intent.WorkSession.BreakMinutes", description: "Intent.WorkSession.BreakMinutes.Description")
    var breakMinutes: Int

    @Property(title: "Intent.WorkSession.HoursWorked", description: "Intent.WorkSession.HoursWorked.Description")
    var hoursWorked: Double

    @Property(title: "Intent.WorkSession.Tasks", description: "Intent.WorkSession.Tasks.Description")
    var tasks: String

    @MainActor
    init?(_ entry: ClockEntry) {
        guard let clockInTime = entry.clockInTime else { return nil }
        id = entry.id
        clockIn = clockInTime
        clockOut = entry.clockOutTime
        breakMinutes = Int((WorkSessionStore.breakTaken(entry) / 60).rounded())
        hoursWorked = WorkSessionStore.hours(WorkSessionStore.worked(entry))
        tasks = (entry.tasks ?? []).map { task in
            let projectName = task.project?.name ?? String(localized: "Tasks.Others")
            return "\(projectName): \(task.taskDescription)"
        }.joined(separator: "; ")
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(clockIn.formatted(date: .abbreviated, time: .omitted))",
            subtitle: "\(timeRangeText) · \(WorkSessionStore.durationText(hoursWorked * 3600))",
            image: .init(systemName: clockOut == nil ? "clock.badge" : "clock")
        )
    }

    var timeRangeText: String {
        let start = clockIn.formatted(date: .omitted, time: .shortened)
        let end = clockOut?.formatted(date: .omitted, time: .shortened)
            ?? String(localized: "Intent.WorkSession.Ongoing")
        return "\(start) – \(end)"
    }

    var hideInSpotlight: Bool { true }

    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = defaultAttributeSet
        attributes.startDate = clockIn
        attributes.endDate = clockOut
        attributes.contentDescription = "\(timeRangeText)\n\(WorkSessionStore.durationText(hoursWorked * 3600))"
        attributes.keywords = [
            String(localized: "Intent.WorkSession.Type"),
            clockIn.formatted(.dateTime.weekday(.wide)),
            clockIn.formatted(.dateTime.month(.wide).year())
        ]
        return attributes
    }
}

@available(iOS 27.3, *)
struct WorkSessionQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [WorkSessionEntity] {
        WorkSessionStore.entries(ids: identifiers).compactMap(WorkSessionEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [WorkSessionEntity] {
        WorkSessionStore.recentEntries(limit: 14).compactMap(WorkSessionEntity.init)
    }
}

@MainActor
enum WorkSessionStore {
    static var modelContext: ModelContext {
        SharedModelContainer.shared.container.mainContext
    }

    static func entries(ids: [String]) -> [ClockEntry] {
        let descriptor = FetchDescriptor<ClockEntry>(predicate: #Predicate { ids.contains($0.id) })
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    static func entry(id: String) -> ClockEntry? {
        entries(ids: [id]).first
    }

    static func recentEntries(limit: Int) -> [ClockEntry] {
        var descriptor = FetchDescriptor<ClockEntry>(sortBy: [SortDescriptor(\.clockInTime, order: .reverse)])
        descriptor.fetchLimit = limit
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    static func allEntries() -> [ClockEntry] {
        (try? modelContext.fetch(FetchDescriptor<ClockEntry>())) ?? []
    }

    static func entries(in interval: DateInterval) -> [ClockEntry] {
        let start = interval.start
        let end = interval.end
        let descriptor = FetchDescriptor<ClockEntry>(
            predicate: #Predicate<ClockEntry> { entry in
                if let clockInTime = entry.clockInTime {
                    clockInTime >= start && clockInTime < end
                } else {
                    false
                }
            },
            sortBy: [SortDescriptor(\.clockInTime)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    /// Worked time with the user's rounding applied; an open session counts up to now.
    static func worked(_ entry: ClockEntry) -> TimeInterval {
        if let worked = entry.roundedTimeWorked(minutes: SettingsManager.shared.timeRoundingMinutes) {
            return max(worked, 0)
        }
        guard let clockInTime = entry.clockInTime else { return 0 }
        let openBreak = (entry.breakTimes ?? []).first { $0.end == nil }
            .map { Date.now.timeIntervalSince($0.start) } ?? 0
        return max(Date.now.timeIntervalSince(clockInTime) - entry.breakTime() - openBreak, 0)
    }

    /// Break time on the same basis as `worked`, so the two add up to the session's length.
    static func breakTaken(_ entry: ClockEntry) -> TimeInterval {
        if entry.clockOutTime != nil {
            return entry.roundedBreakTime(minutes: SettingsManager.shared.timeRoundingMinutes)
        }
        let openBreak = (entry.breakTimes ?? []).first { $0.end == nil }
            .map { Date.now.timeIntervalSince($0.start) } ?? 0
        return entry.breakTime() + openBreak
    }

    static func hours(_ interval: TimeInterval) -> Double {
        (interval / 36).rounded() / 100
    }

    nonisolated static func durationText(_ interval: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = .full
        return formatter.string(from: interval) ?? ""
    }
}

@available(iOS 27.3, *)
@MainActor
enum WorkSessionIndexer {
    private static var pendingTask: Task<Void, Never>?

    private static var stateURL: URL {
        URL.applicationSupportDirectory.appending(path: "WorkSessionIndex.json")
    }

    static func startObserving() {
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { _ in
            Task { @MainActor in
                scheduleReindex()
            }
        }
        scheduleReindex()
    }

    static func scheduleReindex() {
        pendingTask?.cancel()
        pendingTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await reindex()
        }
    }

    private static func signature(of entity: WorkSessionEntity) -> String {
        let clockOut = entity.clockOut.map { "\($0.timeIntervalSince1970)" } ?? "open"
        let clockIn = "\(entity.clockIn.timeIntervalSince1970)"
        return [clockIn, clockOut, "\(entity.breakMinutes)", "\(entity.hoursWorked)", entity.tasks]
            .joined(separator: "|")
    }

    private static func loadState() -> [String: String]? {
        guard let data = try? Data(contentsOf: stateURL) else { return nil }
        return try? JSONDecoder().decode([String: String].self, from: data)
    }

    private static func saveState(_ state: [String: String]) {
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(state).write(to: stateURL, options: .atomic)
        } catch {
            log("WorkSessionIndexer: Error saving state: \(error)", prefix: "HINA")
        }
    }

    private static func reindex() async {
        let entities = WorkSessionStore.allEntries().compactMap(WorkSessionEntity.init)
        let current = Dictionary(entities.map { ($0.id, signature(of: $0)) }, uniquingKeysWith: { first, _ in first })
        let previous = loadState()
        let changed = entities.filter { $0.clockOut == nil || previous?[$0.id] != current[$0.id] }
        let index = CSSearchableIndex.default()
        do {
            if let previous {
                let removedIDs = previous.keys.filter { current[$0] == nil }
                if !removedIDs.isEmpty {
                    try await index.deleteAppEntities(identifiedBy: removedIDs, ofType: WorkSessionEntity.self)
                }
            } else {
                try await index.deleteAppEntities(ofType: WorkSessionEntity.self)
            }
            if !changed.isEmpty {
                try await index.indexAppEntities(changed)
            }
            saveState(current)
            log("WorkSessionIndexer: Indexed \(changed.count) of \(entities.count) sessions", prefix: "HINA")
        } catch {
            log("WorkSessionIndexer: Error indexing: \(error)", prefix: "HINA")
        }
    }
}
