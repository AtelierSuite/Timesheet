//
//  TasksEditorView.swift
//  WorkingHour
//
//  Created by Assistant on 2026/02/07.
//

import Komponents
import SwiftData
import SwiftUI

struct TasksEditorView: View {
    @Environment(\.dismiss) var dismiss

    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<Project> { $0.isActive }, sort: [SortDescriptor(\.name)])
    private var activeProjects: [Project]

    var entry: ClockEntry

    // Tracks task description text per project ID
    @State private var projectDescriptions: [String: String] = [:]
    @State private var othersDescription: String = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(activeProjects) { project in
                    Section {
                        TextField("Tasks.Description.Placeholder",
                                  text: binding(for: project.id),
                                  axis: .vertical)
                        .lineLimit(3...6)
                    } header: {
                        Label(project.name, systemImage: "folder.fill")
                            .font(.headline)
                            .foregroundStyle(.accent)
                    }
                }

                Section {
                    TextField("Tasks.Others.Placeholder",
                              text: $othersDescription,
                              axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    Label("Tasks.Others", systemImage: "ellipsis.circle.fill")
                        .font(.headline)
                        .foregroundStyle(.orange)
                } footer: {
                    Text("Tasks.Others.Footer")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Tasks.Title")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if #available(iOS 26, *) {
                        Button(role: .cancel) {
                            dismiss()
                        }
                    } else {
                        CloseButton {
                            dismiss()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if #available(iOS 26, *) {
                        Button(role: .confirm) {
                            saveTasks()
                            dismiss()
                        }
                    } else {
                        Button("Shared.Done") {
                            saveTasks()
                            dismiss()
                        }
                    }
                }
            }
            .onAppear {
                loadTasks()
            }
        }
    }

    private func binding(for projectId: String) -> Binding<String> {
        Binding(
            get: { projectDescriptions[projectId] ?? "" },
            set: { projectDescriptions[projectId] = $0 }
        )
    }

    private func loadTasks() {
        for task in entry.tasks ?? [] {
            if let project = task.project {
                projectDescriptions[project.id] = task.taskDescription
            } else {
                othersDescription = task.taskDescription
            }
        }
    }

    private func saveTasks() {
        // Lookup of existing tasks by project ID (nil key = "others").
        var existingByProjectId: [String?: ProjectTask] = [:]
        for task in entry.tasks ?? [] {
            existingByProjectId[task.project?.id] = task
        }

        for (projectId, description) in projectDescriptions {
            let trimmed = description.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                if let existing = existingByProjectId[projectId] {
                    modelContext.delete(existing)
                }
            } else if let existing = existingByProjectId[projectId] {
                existing.taskDescription = trimmed
            } else {
                let project = activeProjects.first { $0.id == projectId }
                let newTask = ProjectTask(taskDescription: trimmed, clockEntry: entry, project: project)
                modelContext.insert(newTask)
            }
        }

        let trimmedOthers = othersDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedOthers.isEmpty {
            if let existing = existingByProjectId[nil] {
                modelContext.delete(existing)
            }
        } else if let existing = existingByProjectId[nil] {
            existing.taskDescription = trimmedOthers
        } else {
            let newTask = ProjectTask(taskDescription: trimmedOthers, clockEntry: entry, project: nil)
            modelContext.insert(newTask)
        }
    }
}
