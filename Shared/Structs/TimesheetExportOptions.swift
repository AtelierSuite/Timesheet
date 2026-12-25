import Foundation

enum TimesheetColumn: Equatable, Sendable {
    case date
    case day
    case startTime
    case endTime
    case breakStart
    case breakEnd
    case breakTime
    case workingTime
    case remarks

    var headerTitle: String {
        switch self {
        case .date: String(localized: "Header.Date")
        case .day: String(localized: "Header.Day")
        case .startTime: String(localized: "Header.StartTime")
        case .endTime: String(localized: "Header.EndTime")
        case .breakStart: String(localized: "Header.BreakStart")
        case .breakEnd: String(localized: "Header.BreakEnd")
        case .breakTime: String(localized: "Header.BreakTime")
        case .workingTime: String(localized: "Header.WorkingTime")
        case .remarks: String(localized: "Header.Remarks")
        }
    }
}

struct TimesheetExportOptions: Equatable, Sendable {
    var includeStartEndTimes: Bool = true
    var includeWorkingHours: Bool = true
    var includeBreakStartEndTimes: Bool = false
    var includeBreakHours: Bool = true
    var includeRemarks: Bool = true

    var activeColumns: [TimesheetColumn] {
        var columns: [TimesheetColumn] = [.date, .day]
        if includeStartEndTimes {
            columns.append(.startTime)
            columns.append(.endTime)
        }
        if includeBreakStartEndTimes {
            columns.append(.breakStart)
            columns.append(.breakEnd)
        }
        if includeBreakHours {
            columns.append(.breakTime)
        }
        if includeWorkingHours {
            columns.append(.workingTime)
        }
        if includeRemarks {
            columns.append(.remarks)
        }
        return columns
    }
}
