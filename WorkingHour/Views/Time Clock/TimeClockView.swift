//
//  TimeClockView.swift
//  Working Hour
//
//  Created by シン・ジャスティン on 2024/11/04.
//

import SwiftData
import SwiftUI

struct TimeClockView: View {

    @Query(
        filter: #Predicate<ClockEntry> { $0.clockOutTime == nil },
        sort: \.clockInTime,
        order: .reverse
    )
    private var activeEntries: [ClockEntry]

    @Query(
        filter: #Predicate<ClockEntry> { $0.clockOutTime != nil },
        sort: \.clockInTime,
        order: .reverse
    )
    private var completedEntries: [ClockEntry]

    var activeEntry: ClockEntry? {
        activeEntries.first
    }

    private func tasks(for entry: ClockEntry) -> [ProjectTask] {
        #if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
        (entry.tasks ?? []).sorted { $0.createdAt < $1.createdAt }
        #else
        entry.tasks ?? []
        #endif
    }

    var lastCompletedEntry: ClockEntry? {
        completedEntries.first
    }

    @State var currentWorkingTime: TimeInterval = 0
    @State var hoursBeforeOvertime: TimeInterval = 0
    @State var timer: Timer?
    @State var showingTasksEditor: Bool = false

    let cornerRadius = 26.0

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12.0) {
                VStack(alignment: .center, spacing: 6.0) {
                    HStack(alignment: .center, spacing: 12.0) {
                        VStack(alignment: .leading, spacing: 4.0) {
                            if let clockInTime = activeEntry?.clockInTime {
                                Text(clockInTime, style: .date)
                                    .foregroundStyle(.secondary)
                                    .fontWeight(.bold)
                                Text(clockInTime, style: .time)
                                    .font(.largeTitle)
                                    .fontWeight(.bold)
                            } else if let lastEntry = lastCompletedEntry,
                                      let clockInTime = lastEntry.clockInTime {
                                Text(clockInTime, style: .date)
                                    .foregroundStyle(.secondary)
                                    .fontWeight(.bold)
                                Text(clockInTime, style: .time)
                                    .font(.largeTitle)
                                    .fontWeight(.bold)
                            } else {
                                Text(Date.sessionReference, style: .date)
                                    .foregroundStyle(.secondary)
                                    .fontWeight(.bold)
                                Text(verbatim: "-")
                                    .font(.largeTitle)
                                    .fontWeight(.bold)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "arrow.right")
                        VStack(alignment: .trailing, spacing: 4.0) {
                            if activeEntry != nil {
                                if let clockOutTime = activeEntry?.clockOutTime {
                                    Text(clockOutTime, style: .date)
                                        .foregroundStyle(.secondary)
                                        .fontWeight(.bold)
                                    Text(clockOutTime, style: .time)
                                        .font(.largeTitle)
                                        .fontWeight(.bold)
                                } else {
                                    Text(verbatim: "-")
                                        .foregroundStyle(.secondary)
                                        .fontWeight(.bold)
                                    Text(verbatim: "-")
                                        .font(.largeTitle)
                                        .fontWeight(.bold)
                                }
                            } else if let lastEntry = lastCompletedEntry,
                                      let clockOutTime = lastEntry.clockOutTime {
                                Text(clockOutTime, style: .date)
                                    .foregroundStyle(.secondary)
                                    .fontWeight(.bold)
                                Text(clockOutTime, style: .time)
                                    .font(.largeTitle)
                                    .fontWeight(.bold)
                            } else {
                                Text(verbatim: "-")
                                    .foregroundStyle(.secondary)
                                    .fontWeight(.bold)
                                Text(verbatim: "-")
                                    .font(.largeTitle)
                                    .fontWeight(.bold)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    if activeEntry == nil || activeEntry?.clockOutTime != nil {
                        Button {
                            clockIn()
                        } label: {
                            Label("TimeClock.Work.ClockIn", systemImage: "figure.walk.arrival")
                                .fontWeight(.semibold)
                                .padding([.top, .bottom], 6.0)
                                .frame(maxWidth: .infinity)
                        }
                        .clipShape(.capsule)
                        .buttonStyle(.borderedProminent)
                        .padding([.top], 2.0)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(.groupedBackground)
                .clipShape(.rect(cornerRadius: cornerRadius))

                if let activeEntry, activeEntry.clockOutTime == nil,
                   let clockInTime = activeEntry.clockInTime {
                    VStack(alignment: .leading, spacing: 6.0) {
                        Text("TimeClock.Work.Title")
                            .foregroundStyle(.secondary)
                            .fontWeight(.bold)
                        #if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
                        Text(formatTimeInterval(Date.sessionReference.timeIntervalSince(clockInTime)))
                            .font(.largeTitle)
                            .fontWeight(.bold)
                        #else
                        Text(clockInTime, style: .relative)
                            .font(.largeTitle)
                            .fontWeight(.bold)
                        #endif

                        if currentWorkingTime > 0 {
                            if currentWorkingTime > hoursBeforeOvertime {
                                HStack(spacing: 6.0) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(.red)
                                    Text("TimeClock.Overtime")
                                        .fontWeight(.semibold)
                                    Text(formatTimeInterval(currentWorkingTime - hoursBeforeOvertime))
                                }
                                .foregroundStyle(.red)
                                .font(.subheadline)
                                .padding(.top, 4.0)
                            } else {
                                let remaining = hoursBeforeOvertime - currentWorkingTime
                                HStack(spacing: 6.0) {
                                    Image(systemName: "clock.badge.checkmark.fill")
                                    Text("TimeClock.Remaining")
                                        .fontWeight(.semibold)
                                    Text(formatTimeInterval(remaining))
                                }
                                .foregroundStyle(.secondary)
                                .font(.subheadline)
                                .padding(.top, 4.0)
                            }
                        }

                        Button {
                            clockOut()
                        } label: {
                            Label("TimeClock.Work.ClockOut", systemImage: "figure.walk.departure")
                                .fontWeight(.semibold)
                                .padding([.top, .bottom], 6.0)
                                .frame(maxWidth: .infinity)
                        }
                        .tint(.red)
                        .disabled(activeEntry.isOnBreak)
                        .clipShape(.capsule)
                        .buttonStyle(.borderedProminent)
                        .padding([.top], 2.0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.groupedBackground)
                    .clipShape(.rect(cornerRadius: cornerRadius))
                }

                if let activeEntry, activeEntry.clockOutTime == nil {
                    VStack(alignment: .leading, spacing: 6.0) {
                        if !(activeEntry.breakTimes ?? []).isEmpty {
                            Group {
                                Text("TimeClock.Break.Title")
                                    .fontWeight(.bold)
                                Group {
                                    if activeEntry.isOnBreak, let openBreak = activeEntry.openBreak {
                                        Text(openBreak.start, style: .relative)
                                    } else {
                                        Text(activeEntry.breakTimeString())
                                    }
                                }
                                .font(.largeTitle)
                                .fontWeight(.bold)
                            }
                            .foregroundStyle(.orange)
                        }
                        Group {
                            if activeEntry.isOnBreak {
                                Button {
                                    endBreak()
                                } label: {
                                    Label("TimeClock.Break.End",
                                          systemImage: "arrowshape.turn.up.backward.badge.clock.fill")
                                    .fontWeight(.semibold)
                                    .padding([.top, .bottom], 6.0)
                                    .frame(maxWidth: .infinity)
                                }
                                .tint(.red)
                            } else {
                                Button {
                                    startBreak()
                                } label: {
                                    Label("TimeClock.Break.Start", systemImage: "cup.and.heat.waves.fill")
                                        .fontWeight(.semibold)
                                        .padding([.top, .bottom], 6.0)
                                        .frame(maxWidth: .infinity)
                                }
                                .tint(.orange)
                            }
                        }
                        .clipShape(.capsule)
                        .buttonStyle(.borderedProminent)
                        .padding([.top], 2.0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.groupedBackground)
                    .clipShape(.rect(cornerRadius: cornerRadius))
                }

                if let activeEntry, activeEntry.clockOutTime == nil {
                    VStack(alignment: .leading, spacing: 6.0) {
                        Text("TimeClock.Tasks.Title")
                            .foregroundStyle(.secondary)
                            .fontWeight(.bold)

                        ForEach(tasks(for: activeEntry)) { task in
                            HStack(spacing: 8.0) {
                                Image(systemName: task.project != nil
                                      ? "folder.fill" : "ellipsis.circle.fill")
                                    .foregroundStyle(task.project != nil ? .accent : .orange)
                                    .font(.caption)
                                Text(task.project?.name ?? String(localized: "Tasks.Others"))
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                            }
                        }

                        Button {
                            showingTasksEditor = true
                        } label: {
                            Label("TimeClock.Tasks.Edit", systemImage: "checklist")
                                .fontWeight(.semibold)
                                .padding([.top, .bottom], 6.0)
                                .frame(maxWidth: .infinity)
                        }
                        .tint(.accent)
                        .clipShape(.capsule)
                        .buttonStyle(.borderedProminent)
                        .padding([.top], 2.0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.groupedBackground)
                    .clipShape(.rect(cornerRadius: cornerRadius))
                }
            }
            .padding([.leading, .trailing], 16.0)
            .padding([.top, .bottom], 12.0)
            .navigationTitle("ViewTitle.TimeClock")
            .toolbarTitleDisplayMode(.inlineLarge)
            .task {
                setupView()
            }
            .onChange(of: activeEntry?.id) { _, _ in
                setupView()
            }
            .onDisappear {
                timer?.invalidate()
                timer = nil
            }
            .sheet(isPresented: $showingTasksEditor) {
                if let activeEntry {
                    TasksEditorView(entry: activeEntry)
                }
            }
        }
    }

    func setupView() {
        if activeEntry != nil {
            startTimer()
        } else {
            timer?.invalidate()
            timer = nil
            currentWorkingTime = 0
        }
    }

    func startTimer() {
        updateWorkingTime()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            updateWorkingTime()
        }
    }

    func updateWorkingTime() {
        guard let activeEntry, let clockInTime = activeEntry.clockInTime else {
            currentWorkingTime = 0
            return
        }
        hoursBeforeOvertime = activeEntry.hoursBeforeOvertime()
        let totalTime = Date.sessionReference.timeIntervalSince(clockInTime)
        let openBreakTime = activeEntry.openBreak.map { Date.sessionReference.timeIntervalSince($0.start) } ?? 0
        currentWorkingTime = totalTime - activeEntry.breakTime() - openBreakTime
    }

    func clockIn() {
        withAnimation(.smooth.speed(2.0)) {
            _ = ClockService.shared.clockIn(source: .manual)
        }
    }

    func clockOut() {
        withAnimation(.smooth.speed(2.0)) {
            _ = ClockService.shared.clockOut(source: .manual)
        }
    }

    func startBreak() {
        withAnimation(.smooth.speed(2.0)) {
            _ = ClockService.shared.startBreak(source: .manual)
        }
    }

    func endBreak() {
        withAnimation(.smooth.speed(2.0)) {
            _ = ClockService.shared.endBreak(source: .manual)
        }
    }

    func formatTimeInterval(_ interval: TimeInterval) -> String {
        interval.hoursAndMinutes(.abbreviated)
    }
}
