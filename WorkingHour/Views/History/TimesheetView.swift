//
//  TimesheetView.swift
//  WorkingHour
//
//  Created by シン・ジャスティン on 2024/10/09.
//

import Komponents
import SwiftData
import SwiftUI

struct TimesheetView: View {

    @Environment(\.modelContext) private var context

    @State var selectedMonth: Int
    @State var selectedYear: Int

    @State var entryBeingEdited: ClockEntry?
    @State var shareableFile: ShareableFile?
    @State private var isExportOptionsOpen: Bool = false
    @State private var isExportFailedAlertPresented: Bool = false

    @Namespace var namespace

    var selectableMonths: [String] {
        return Calendar.current.monthSymbols
    }

    var selectableYears: [Int] {
        let startYear = 2024
        let endYear = Calendar.current.component(.year, from: .sessionReference)
        return Array(startYear...endYear)
    }

    init() {
        _selectedMonth = State(initialValue: Calendar.current.component(.month, from: .sessionReference))
        _selectedYear = State(initialValue: Calendar.current.component(.year, from: .sessionReference))
    }

    var body: some View {
        NavigationStack {
            TimesheetList(
                month: selectedMonth,
                year: selectedYear,
                entryBeingEdited: $entryBeingEdited,
                namespace: namespace
            )
            .listStyle(.plain)
            .navigationTitle("ViewTitle.Timesheet")
            .toolbarTitleDisplayMode(.inlineLarge)
            .safeAreaInset(edge: .top, spacing: 0.0) {
                HStack(alignment: .center, spacing: 8.0) {
                    Picker("Shared.Month", selection: $selectedMonth) {
                        ForEach(
                            Array(selectableMonths.enumerated()),
                            id: \.offset
                        ) { index, month in
                            Text(month)
                                .tag(index + 1)
                        }
                    }
                    Picker("Shared.Year", selection: $selectedYear) {
                        ForEach(selectableYears, id: \.self) { year in
                            Text(String(year))
                                .tag(year)
                        }
                    }
                    Spacer()
                    Menu {
                        Section("Export.Section.Timesheet") {
                            Button("Excel", systemImage: "tablecells") {
                                share(.timesheetExcel)
                            }
                            Button("CSV", systemImage: "doc.text") {
                                share(.timesheetCSV)
                            }
                            Button("PDF", systemImage: "doc.richtext") {
                                share(.timesheetPDF)
                            }
                        }
                        Section("Export.Section.Overtime") {
                            Button("Excel", systemImage: "tablecells") {
                                share(.overtimeExcel)
                            }
                            Button("CSV", systemImage: "doc.text") {
                                share(.overtimeCSV)
                            }
                        }
                        Section {
                            Button("Export.Options", systemImage: "slider.horizontal.3") {
                                isExportOptionsOpen = true
                            }
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                .padding(.horizontal, 20.0)
                .padding(.vertical, 8.0)
                .glassEffect(.regular, in: .rect(cornerRadius: 28.0))
                .padding(.horizontal, 20.0)
                .sheet(item: $shareableFile) { file in
                    ShareSheet(activityItems: [file.url])
                }
                .sheet(isPresented: $isExportOptionsOpen) {
                    NavigationStack {
                        ExportOptionsView(showsCloseButton: true)
                    }
                    .presentationDetents([.medium, .large])
                }
            }
            .alert("Export.Failed", isPresented: $isExportFailedAlertPresented) {}
            #if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
            .task {
                switch UserDefaults.standard.string(forKey: "ScreenshotDetail") {
                case "session":
                    var query = FetchDescriptor<ClockEntry>(sortBy: [SortDescriptor(\.clockInTime, order: .reverse)])
                    query.fetchLimit = 1
                    entryBeingEdited = try? context.fetch(query).first
                case "export":
                    isExportOptionsOpen = true
                default: break
                }
            }
            #endif
            .sheet(item: $entryBeingEdited) { entry in
                EntryEditor(entry)
                    .navigationTransition(.zoom(sourceID: entry.id, in: namespace))
            }
        }
    }

    private func share(_ format: TimesheetExportFormat) {
        let exporter = TimesheetExporter(modelContext: context, settingsManager: .shared)
        if let url = exporter.export(format, month: selectedMonth, year: selectedYear) {
            shareableFile = ShareableFile(url: url)
        } else {
            isExportFailedAlertPresented = true
        }
    }
}

struct TimesheetList: View {
    @Environment(\.modelContext) var modelContext
    @Query var entries: [ClockEntry]
    @Binding var entryBeingEdited: ClockEntry?

    var namespace: Namespace.ID

    init(month: Int, year: Int, entryBeingEdited: Binding<ClockEntry?>, namespace: Namespace.ID) {
        self._entryBeingEdited = entryBeingEdited

        let predicate = WorkSessionStore.predicate(in: WorkSessionStore.month(month, year: year))
        _entries = Query(filter: predicate, sort: [SortDescriptor(\.clockInTime, order: .reverse)])

        self.namespace = namespace
    }

    var body: some View {
        if entries.isEmpty {
            ContentUnavailableView(
                LocalizedStringKey("Timesheet.NoEntries"),
                systemImage: "clock.badge.xmark",
                description: Text(LocalizedStringKey("Timesheet.NoEntriesMessage"))
            )
        } else {
            List(entries) { entry in
                Button {
                    entryBeingEdited = entry
                } label: {
                    EntryRow(entry: entry)
                        .matchedTransitionSource(id: entry.id, in: namespace)
                }
                .listRowSeparator(.hidden)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    if entry.clockOutTime != nil {
                        Button("Shared.Delete", systemImage: "xmark") {
                            modelContext.delete(entry)
                        }
                        .tint(.red)
                    }
                }
            }
        }
    }
}
