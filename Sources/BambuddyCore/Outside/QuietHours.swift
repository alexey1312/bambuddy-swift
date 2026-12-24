import Foundation

/// The part of the day in which a message has no sound.
public struct QuietHours: Codable, Equatable, Sendable {
    /// Hours from 0 to 23. The end can be on the next day.
    public var start: Int
    public var end: Int

    public init(start: Int = 22, end: Int = 8) {
        self.start = min(max(start, 0), 23)
        self.end = min(max(end, 0), 23)
    }

    /// The same start and end mean the complete day.
    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        if start < end {
            return hour >= start && hour < end
        }
        return hour >= start || hour < end
    }
}
