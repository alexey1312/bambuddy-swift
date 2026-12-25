import Foundation

/// One look at the printers while the app is closed. The host starts it and shows its events.
public enum BackgroundCheck {
    public struct Answer: Equatable, Sendable {
        public var events: [PrintEvent]
        /// The messages have no sound now.
        public var isQuiet: Bool
        /// nil when no print has an end. The regular checks of the system continue.
        public var next: Date?

        public init(events: [PrintEvent] = [], isQuiet: Bool = false, next: Date? = nil) {
            self.events = events
            self.isQuiet = isQuiet
            self.next = next
        }
    }

    /// nil when there is nothing to do: the messages are off, or the app has no server.
    public static func run(_ services: AppServices) async -> Answer? {
        guard services.preferences.loadMessages(), let session = services.store.load(), !session.isDemo else {
            return nil
        }
        // Away from home there is no answer. The memory stays, so the next check finds the change.
        guard case let .success(snapshots) = await PrinterReader.read(services) else { return Answer() }
        let now = services.clock.now()
        return Answer(
            events: remember(snapshots, services.preferences),
            isQuiet: services.preferences.loadQuiet()?.contains(now) == true,
            next: next(snapshots, now: now),
        )
    }

    /// An open app calls this and ignores the events, because the user sees the change.
    @discardableResult
    public static func remember(_ snapshots: [PrinterSnapshot], _ preferences: any PreferenceStore) -> [PrintEvent] {
        let old = preferences.loadPrinterMemory()
        var memory = old
        let events = memory.update(snapshots)
        if memory != old {
            preferences.savePrinterMemory(memory)
        }
        return events
    }

    /// One minute after the end of the print that ends first.
    public static func next(_ snapshots: [PrinterSnapshot], now: Date) -> Date? {
        snapshots.compactMap { snapshot -> Date? in
            guard snapshot.status.phase == .printing, let minutes = snapshot.status.remainingMinutes else { return nil }
            // The last layers can need more time than the printer says.
            return now.addingTimeInterval(minutes > 0 ? Double(minutes + 1) * 60 : 300)
        }.min()
    }
}
