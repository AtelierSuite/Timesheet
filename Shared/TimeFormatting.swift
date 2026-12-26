import Foundation

extension TimeInterval {
    nonisolated func hoursAndMinutes(_ style: DateComponentsFormatter.UnitsStyle) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = style
        return formatter.string(from: max(.zero, self)) ?? ""
    }
}

extension Date {
    init(secondsSinceMidnight seconds: Int) {
        var components = DateComponents()
        components.hour = seconds / 3600
        components.minute = (seconds % 3600) / 60
        self = Calendar.current.date(from: components) ?? Date()
    }

    var secondsSinceMidnight: Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: self)
        return (components.hour ?? 0) * 3600 + (components.minute ?? 0) * 60
    }

    var shortTimeString: String {
        DateFormatter.localizedString(from: self, dateStyle: .none, timeStyle: .short)
    }
}
