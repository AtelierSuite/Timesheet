import Foundation
import SwiftData

extension Date {
    static var sessionReference: Date {
        #if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
        Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 29, hour: 9, minute: 41))!
        #else
        .now
        #endif
    }
}

#if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
@MainActor
enum ScreenshotSessions {
    static func seed(in context: ModelContext) {
        guard context.container.configurations.allSatisfy(\.isStoredInMemoryOnly),
              (try? context.fetchCount(FetchDescriptor<Project>())) == 0 else { return }
        let japanese = Locale.preferredLanguages.first?.hasPrefix("ja") == true
        let projects = japanese
            ? ["ミレニアム文化祭", "ゲーム開発部", "エンジニア部"]
            : ["Millennium Festival", "Game Development Club", "Engineering Club"]
        let tasks = japanese
            ? ["出展団体の案内図を仕上げる", "新ステージの動作を確認", "展示用ドローンを組み立てる"]
            : ["Finish the map of club exhibits", "Playtest the new level", "Assemble the display drone"]
        let gameTasks = japanese
            ? ["スコア表示をテスト", "主人公のドット絵を描く", "チュートリアルを調整", "テスト会の感想を整理",
               "ステージの背景を仕上げる", "体験版を準備", "アリスと操作方法を確認"]
            : ["Test the score counter", "Draw hero sprites", "Balance the tutorial", "Review playtest notes",
               "Finish the stage background", "Prepare a playable demo", "Check the controls with Aris"]
        var gameTaskIndex = 0
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .sessionReference)
        let groups = projects.map { name in
            let project = Project(name: name)
            project.id = name
            project.createdAt = today.addingTimeInterval(Double(projects.firstIndex(of: name) ?? 0))
            context.insert(project)
            return project
        }
        SettingsManager.shared.currencyCode = japanese ? "JPY" : "USD"
        SettingsManager.shared.hourlyRate = japanese ? 1850 : 22
        let first = UserDefaults.standard.bool(forKey: "ScreenshotHistory") ? 1 : 0
        for index in first..<29 {
            let day = calendar.date(byAdding: .day, value: -index, to: today)!
            if calendar.isDateInWeekend(day) { continue }
            let start = day.addingTimeInterval(index == 0 ? 28800 : 32400)
            let entry = ClockEntry(start)
            entry.id = "shift-\(index)"
            context.insert(entry)
            if index > 0 {
                entry.clockOutTime = start.addingTimeInterval(Double(8 * 3600 + ((index * 7) % 11) * 900))
                let pause = Break(start: start.addingTimeInterval(10800), end: start.addingTimeInterval(14400))
                pause.id = "break-\(index)"
                pause.clockEntry = entry
                context.insert(pause)
            }
            for projectIndex in index == 0 ? Array(groups.indices) : [index % groups.count] {
                let description: String
                if projectIndex == 1 && index > 0 {
                    description = gameTasks[gameTaskIndex % gameTasks.count]
                    gameTaskIndex += 1
                } else {
                    description = tasks[projectIndex]
                }
                let task = ProjectTask(taskDescription: description, clockEntry: entry, project: groups[projectIndex])
                task.id = "task-\(index)-\(projectIndex)"
                task.createdAt = start.addingTimeInterval(Double(projectIndex) * 60)
                context.insert(task)
            }
        }
        try! context.save()
    }
}
#endif
