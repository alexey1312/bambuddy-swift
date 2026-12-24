import Foundation

/// What the push service knows about this phone.
public struct PushProfile: Codable, Equatable, Sendable {
    public struct NamedPrinter: Codable, Equatable, Sendable {
        public var id: Int
        public var name: String

        public init(id: Int, name: String) {
            self.id = id
            self.name = name
        }
    }

    /// The hours without a sound, in the time zone of the phone.
    public struct Quiet: Codable, Equatable, Sendable {
        public var start: Int
        public var end: Int
        public var zone: String

        public init(start: Int, end: Int, zone: String) {
            self.start = start
            self.end = end
            self.zone = zone
        }
    }

    public var token: String
    /// A debug build uses the test server of Apple.
    public var isSandbox: Bool
    public var language: String
    public var printers: [NamedPrinter]
    /// Apple starts a Live Activity with this token while the app is closed.
    public var startToken: String?
    public var quiet: Quiet?

    public init(
        token: String, isSandbox: Bool, language: String, printers: [NamedPrinter], startToken: String? = nil,
        quiet: Quiet? = nil,
    ) {
        self.quiet = quiet
        self.token = token
        self.isSandbox = isSandbox
        self.language = language
        self.printers = printers
        self.startToken = startToken
    }
}

/// The two secrets of this phone.
public struct PushKeys: Codable, Equatable, Sendable {
    /// Bambuddy sends its events with this one.
    public var hook: String
    /// The app changes the data of the phone with this one.
    public var manage: String

    public init(hook: String, manage: String) {
        self.hook = hook
        self.manage = manage
    }
}

/// The service that gives the events of Bambuddy to Apple. Its code is in the folder `push`.
public struct PushService: Sendable {
    public static let address = URL(string: "https://layerbay-push.proteinunit.dev")

    private struct Activity: Encodable {
        let printer: String
        let token: String?
        let progress: Int

        private enum Key: CodingKey {
            case printer, token, progress
        }

        /// The service needs a null for an activity without a token.
        func encode(to encoder: any Encoder) throws {
            var fields = encoder.container(keyedBy: Key.self)
            try fields.encode(printer, forKey: .printer)
            try fields.encode(token, forKey: .token)
            try fields.encode(progress, forKey: .progress)
        }
    }

    private let address: URL
    private let transport: any BambuddyTransport

    public init(address: URL, transport: any BambuddyTransport) {
        self.address = address
        self.transport = transport
    }

    /// The address that Bambuddy calls.
    public func webhook(_ keys: PushKeys) -> URL {
        address.appending(path: "v1/hook").appending(path: keys.hook)
    }

    public func add(_ profile: PushProfile) async throws -> PushKeys {
        let data = try await call("POST", "v1/devices", body: JSONEncoder().encode(profile))
        guard let keys = try? JSONDecoder().decode(PushKeys.self, from: data) else { throw APIError.badAnswer }
        return keys
    }

    public func update(_ profile: PushProfile, _ keys: PushKeys) async throws {
        _ = try await call("PUT", "v1/device", keys, body: JSONEncoder().encode(profile))
    }

    /// `token` is nil when the activity does not exist any more.
    public func setActivity(printer: String, token: String?, progress: Int, _ keys: PushKeys) async throws {
        let activity = Activity(printer: printer, token: token, progress: progress)
        _ = try await call("PUT", "v1/device/activity", keys, body: JSONEncoder().encode(activity))
    }

    public func remove(_ keys: PushKeys) async throws {
        _ = try await call("DELETE", "v1/device", keys)
    }

    private func call(
        _ method: String,
        _ path: String,
        _ keys: PushKeys? = nil,
        body: Data? = nil,
    ) async throws -> Data {
        var headers = ["Accept": "application/json"]
        if body != nil {
            headers["Content-Type"] = "application/json"
        }
        if let keys {
            headers["Authorization"] = "Bearer \(keys.manage)"
        }
        let request = HTTPRequest(method: method, url: address.appending(path: path), headers: headers, body: body)
        let response: HTTPResponse
        do {
            response = try await transport.send(request)
        } catch {
            throw APIError(error)
        }
        switch response.status {
        case 200 ..< 300: return response.body
        case 401: throw APIError.unauthorized
        default: throw APIError.rejected(status: response.status, message: nil)
        }
    }
}

// MARK: Bambuddy

private struct Webhook: Encodable {
    static let events = [
        "print_start", "print_progress", "print_complete", "print_failed", "print_stopped", "print_paused",
        "printer_error", "ai_failure_detection",
        // The helper sends the progress in small steps as a connected app.
        "app_message",
    ]
    /// The server switches these on by itself, but the app does not use them.
    static let otherEvents = [
        "billing_charge_failed", "ams_drying_suspended", "plate_not_empty", "plate_changer_empty",
        "print_confirm_request", "queue_job_waiting", "queue_job_skipped", "queue_job_failed",
    ]

    let name: String
    let url: String

    func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: AnyKey.self)
        try fields.encode(name, forKey: AnyKey("name"))
        try fields.encode("webhook", forKey: AnyKey("provider_type"))
        try fields.encode(["webhook_url": url, "payload_format": "generic"], forKey: AnyKey("config"))
        // A picture is large, and the app does not show it.
        try fields.encode(false, forKey: AnyKey("attach_photo"))
        for event in Self.events {
            try fields.encode(true, forKey: AnyKey("on_" + event))
        }
        for event in Self.otherEvents {
            try fields.encode(false, forKey: AnyKey("on_" + event))
        }
    }
}

private struct TestPayload: Decodable {
    let success: Bool
    let message: String?
}

private struct CreatedPayload: Decodable {
    let id: Int
}

public extension BambuddyClient {
    /// Tells the server to send the events of the prints to this address. The result is the number of the entry.
    func addWebhook(name: String, url: URL) async throws -> Int {
        let hook = Webhook(name: name, url: url.absoluteString)
        return try await decode(CreatedPayload.self, from: call("POST", "notifications/", body: hook)).id
    }

    /// A webhook of version 0.4.1 does not take the messages of the helper, and one before 0.8 has no alarms of AI.
    func permitHelper(webhook id: Int) async throws {
        _ = try await call("PATCH", "notifications/\(id)", body: [
            "on_app_message": true, "on_ai_failure_detection": true,
        ])
    }

    func removeWebhook(_ id: Int) async throws {
        _ = try await call("DELETE", "notifications/\(id)")
    }

    /// The server sends one test event now. A failed test is an error with the reason of the server.
    func testWebhook(_ id: Int) async throws {
        let result = try await decode(TestPayload.self, from: call("POST", "notifications/\(id)/test"))
        guard result.success else { throw APIError.rejected(status: 502, message: result.message) }
    }
}
