import BambuddyAPI
import Foundation

/// Decides when the app asks for a rating: after a success, and seldom.
public struct RatingMemory: Codable, Equatable, Sendable {
    static let prints = 3
    static let firstDays = 3.0
    static let pauseDays = 120.0
    private static let day = 86400.0

    private(set) var finished = 0
    private(set) var first: Date?
    private(set) var asked: Date?
    /// The result that each printer shows. The same result counts one time.
    private var results: [Int: String] = [:]

    public init() {}

    /// Counts the new finished prints. The answer is true when the app asks now.
    public mutating func update(_ printers: [PrinterSnapshot], now: Date) -> Bool {
        var isNew = false
        for printer in printers {
            if printer.status.phase.hasPrint {
                results[printer.id] = nil
            } else if printer.status.phase == .finished {
                let key = LivePrint.key(printer: printer.id, job: printer.status.jobName ?? "")
                if results.updateValue(key, forKey: printer.id) != key {
                    finished += 1
                    first = first ?? now
                    isNew = true
                }
            }
        }
        guard isNew, finished >= Self.prints,
              let first, now.timeIntervalSince(first) >= Self.firstDays * Self.day,
              asked.map({ now.timeIntervalSince($0) >= Self.pauseDays * Self.day }) ?? true,
              !printers.contains(where: { $0.status.phase == .paused || $0.status.phase == .failed })
        else { return false }
        asked = now
        return true
    }
}
