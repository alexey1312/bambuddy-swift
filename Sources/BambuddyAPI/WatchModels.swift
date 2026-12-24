import Foundation

/// What the failure detection of the server says about a print.
public enum WatchVerdict: String, Codable, Sendable {
    /// The print looks good.
    case safe
    case warning, failure
    /// The detection started, but it has no picture yet.
    case unknown
    /// The detection has no picture or no connection, so nobody looks at the print.
    case error

    /// The person must look at the print.
    public var isAlarm: Bool {
        self == .warning || self == .failure
    }
}

/// The state of the failure detection. A printer without a print has no verdict.
public struct FailureWatch: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var verdicts: [Int: WatchVerdict]

    public init(isEnabled: Bool, verdicts: [Int: WatchVerdict] = [:]) {
        self.isEnabled = isEnabled
        self.verdicts = verdicts
    }

    public init(from decoder: any Decoder) throws {
        struct Reading: Decodable {
            let verdict: WatchVerdict

            init(from decoder: any Decoder) throws {
                // A word of a later server must not look like a good print.
                verdict = try LenientContainer(decoder).string("class").flatMap(WatchVerdict.init) ?? .unknown
            }
        }
        let source = try LenientContainer(decoder)
        isEnabled = source.bool("enabled") ?? false
        verdicts = [:]
        for (key, reading) in source.value("per_printer", [String: Reading].self) ?? [:] {
            if let id = Int(key) {
                verdicts[id] = reading.verdict
            }
        }
    }
}

/// One moment when the detection saw something.
public struct WatchEvent: Codable, Equatable, Sendable, Identifiable {
    public var printerID: Int
    public var job: String?
    public var date: Date
    public var verdict: WatchVerdict

    public var id: String {
        "\(printerID)-\(date.timeIntervalSince1970)"
    }

    public init(printerID: Int, job: String?, date: Date, verdict: WatchVerdict) {
        self.printerID = printerID
        self.job = job
        self.date = date
        self.verdict = verdict
    }

    public init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        printerID = try source.id("printer_id")
        job = source.string("task_name")
        date = source.date("timestamp") ?? .distantPast
        verdict = source.string("class").flatMap(WatchVerdict.init) ?? .unknown
    }
}

struct WatchHistoryPayload: Decodable, Sendable {
    let events: [WatchEvent]

    init(from decoder: any Decoder) throws {
        events = try LenientContainer(decoder).list("history", WatchEvent.self)
    }
}

public extension BambuddyClient {
    func failureWatch() async throws -> FailureWatch {
        try await get("obico/printer-status")
    }

    /// The last moments, the newest first. The server forgets them at its restart.
    func watchEvents() async throws -> [WatchEvent] {
        try await get("obico/status", as: WatchHistoryPayload.self).events
    }
}
