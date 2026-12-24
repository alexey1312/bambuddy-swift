import BambuddyAPI
import Foundation

/// One active print in the form that the system shows outside the app.
public struct LivePrint: Codable, Hashable, Sendable {
    public var printerID: Int
    public var printerName: String
    public var job: String
    public var phase: PrinterPhase
    /// From 0 to 100: the last value that the printer confirmed.
    public var progress: Int
    public var layer: Int?
    public var totalLayers: Int?
    public var end: Date?
    public var color: String?

    public init(
        printerID: Int, printerName: String, job: String, phase: PrinterPhase, progress: Int, layer: Int? = nil,
        totalLayers: Int? = nil, end: Date? = nil, color: String? = nil,
    ) {
        self.printerID = printerID
        self.printerName = printerName
        self.job = job
        self.phase = phase
        self.progress = progress
        self.layer = layer
        self.totalLayers = totalLayers
        self.end = end
        self.color = color
    }

    /// nil when the printer has no print and no result.
    public init?(_ snapshot: PrinterSnapshot, now: Date) {
        let status = snapshot.status
        guard status.phase.hasPrint || status.phase == .finished || status.phase == .failed else { return nil }
        let color = status.slots.first { $0.id == status.activeSlot }?.color
        self.init(
            printerID: snapshot.id, printerName: snapshot.printer.name, job: status.jobName ?? snapshot.printer.name,
            phase: status.phase,
            progress: status.phase == .finished ? 100 : Int((status.progress ?? 0).rounded(.down)),
            layer: status.layer, totalLayers: status.totalLayers,
            end: status.phase == .printing
                ? status.remainingMinutes.map { now.addingTimeInterval(Double($0) * 60) } : nil,
            color: color,
        )
    }

    public var isActive: Bool {
        phase.hasPrint
    }

    /// The same print has the same key, so the app shows it one time.
    public var key: String {
        Self.key(printer: printerID, job: job)
    }

    /// The printer and the events of Bambuddy write the same name in different forms.
    public static func key(printer: Int, job: String) -> String {
        var name = job.lowercased().replacingOccurrences(of: "_", with: " ")
        for ending in [".3mf", ".gcode"] where name.hasSuffix(ending) {
            name.removeLast(ending.count)
        }
        return "\(printer)/\(name)"
    }

    /// The system permits only some updates. A small change is not worth one.
    public func isNews(after old: LivePrint) -> Bool {
        if phase != old.phase || job != old.job || progress != old.progress || (end == nil) != (old.end == nil) {
            return true
        }
        guard let end, let oldEnd = old.end else { return false }
        return abs(end.timeIntervalSince(oldEnd)) >= 120
    }
}

/// Something that the user wants to know.
public struct PrintEvent: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case finished, failed, paused
    }

    public var kind: Kind
    public var printerID: Int
    public var printerName: String
    public var job: String
    /// The words of the printer.
    public var reason: String?
    /// The app has its own words for an empty spool.
    public var isOutOfFilament = false
}

/// Remembers the last state of each printer and finds what changed.
public struct PrinterMemory: Codable, Equatable, Sendable {
    private struct Entry: Codable, Equatable, Sendable {
        var phase: PrinterPhase
        var job: String?
    }

    private var entries: [Int: Entry] = [:]

    public init() {}

    public mutating func update(_ snapshots: [PrinterSnapshot]) -> [PrintEvent] {
        let events = snapshots.compactMap { snapshot -> PrintEvent? in
            let status = snapshot.status
            // An offline printer keeps its entry. The next connection shows if something changed.
            guard status.phase != .offline, status.phase != .unknown else { return nil }
            let new = Entry(phase: status.phase, job: status.jobName)
            let old = entries.updateValue(new, forKey: snapshot.id)
            guard let old, let kind = Self.change(from: old, to: new) else { return nil }
            let problem = kind == .finished ? nil : status.problems.first(where: \.needsUser)
            return PrintEvent(
                kind: kind, printerID: snapshot.id, printerName: snapshot.printer.name,
                job: status.jobName ?? old.job ?? snapshot.printer.name,
                reason: problem?.text, isOutOfFilament: problem?.emptyPlace != nil,
            )
        }
        let known = Set(snapshots.map(\.id))
        entries = entries.filter { known.contains($0.key) }
        return events
    }

    private static func change(from old: Entry, to new: Entry) -> PrintEvent.Kind? {
        // A complete print can run between two reads.
        let isNewPrint = new.job != old.job
        return switch new.phase {
        case .finished where old.phase != .finished || isNewPrint: .finished
        case .failed where old.phase != .failed || isNewPrint: .failed
        case .paused where old.phase != .paused || isNewPrint: .paused
        default: nil
        }
    }
}

/// The host shows messages of the system. A host without messages gives none to the services.
public protocol PrintNotifier: Sendable {
    /// Asks for the permission one time. After that, it gives the decision of the user.
    func authorize() async -> Bool
    /// The address of this phone at Apple. nil without a network or on a simulator.
    func deviceToken() async -> String?
    /// A debug build uses the test server of Apple.
    var isSandbox: Bool { get }
}

/// Reads the printers without the app, for a widget or for a check in the background.
public enum PrinterReader {
    public enum Failure: Error, Equatable, Sendable {
        case noSession, noAnswer
    }

    public static func read(_ services: AppServices) async -> Result<[PrinterSnapshot], Failure> {
        guard let session = services.store.load(), session.credential != nil else { return .failure(.noSession) }
        let client = services.client(for: session)
        guard let printers = try? await PrinterHub.read(client, known: [:]) else { return .failure(.noAnswer) }
        return .success(printers.sorted(by: PrinterSnapshot.comesBefore))
    }

    /// The picture of the print that runs now.
    public static func cover(of printer: Int, _ services: AppServices) async -> Data? {
        guard let session = services.store.load() else { return nil }
        return try? await services.client(for: session).coverImage(printer: printer)
    }
}

/// The address of a printer inside the app.
public enum PrinterLink {
    public static let scheme = "layerbay"

    public static func url(_ printer: Int) -> URL? {
        URL(string: "\(scheme)://printer/\(printer)")
    }

    public static func printer(in url: URL) -> Int? {
        guard url.scheme == scheme, url.host() == "printer" else { return nil }
        return Int(url.lastPathComponent)
    }
}
