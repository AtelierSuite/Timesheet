//
//  ActivityAttributes.swift
//  WorkingHour
//
//  Created by シン・ジャスティン on 2026/02/08.
//

import ActivityKit
import Foundation

struct UshioAttributes: ActivityAttributes {
    let entryId: String

    struct ContentState: Decodable, Encodable, Hashable {
        var clockInTime: Date
        var clockOutTime: Date?
        var isOnBreak: Bool
        var breakStartTime: Date?
        var totalBreakTime: TimeInterval
        var standardWorkingHours: TimeInterval
        var defaultBreakDuration: TimeInterval
    }
}

extension UshioAttributes.ContentState {
    var breakEndDate: Date? {
        guard isOnBreak, defaultBreakDuration > 0, let breakStartTime else { return nil }
        return breakStartTime.addingTimeInterval(defaultBreakDuration)
    }

    var isExceedingBreak: Bool {
        guard let breakEndDate else { return false }
        return Date.now >= breakEndDate
    }

    var endWorkDate: Date {
        clockInTime
            .addingTimeInterval(totalBreakTime)
            .addingTimeInterval(standardWorkingHours)
    }
}
