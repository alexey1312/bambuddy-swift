import Foundation

public enum Credential: Equatable, Sendable, Codable {
    case none
    case token(String)
    case apiKey(String)
}

/// The typed API of a server. It has no state except the short-lived camera token.
public struct BambuddyClient: Sendable {
    public let address: ServerAddress
    public let credential: Credential
    private let transport: any BambuddyTransport
    private let cameraToken = CameraToken()
    private let onSessionEnd: (@Sendable () -> Void)?

    /// `onSessionEnd` runs when the server refuses the credential itself, not a camera token or a password.
    public init(
        address: ServerAddress, credential: Credential, transport: any BambuddyTransport,
        onSessionEnd: (@Sendable () -> Void)? = nil,
    ) {
        self.onSessionEnd = onSessionEnd
        self.address = address
        self.credential = credential
        self.transport = transport
    }

    // MARK: Session

    public func authStatus() async throws -> AuthStatus {
        try await get("auth/status")
    }

    public func login(username: String, password: String) async throws -> LoginResult {
        let body = ["username": username, "password": password]
        let response = try await exchange(request("POST", "auth/login", body: body))
        let result = try decode(LoginPayload.self, from: response.body).result
        guard case var .needsCode(challenge) = result else { return result }
        challenge.cookie = response.cookie?.split(separator: ";").first.map(String.init)
        return .needsCode(challenge)
    }

    public func verifyCode(_ code: String, method: String, challenge: CodeChallenge) async throws -> LoginResult {
        let body = ["pre_auth_token": challenge.ticket, "code": code, "method": method]
        var request = try request("POST", "auth/2fa/verify", body: body)
        request.headers["Cookie"] = challenge.cookie
        return try await decode(LoginPayload.self, from: exchange(request).body).result
    }

    /// The name of the account. An API key has no name.
    public func accountName() async throws -> String? {
        try await get("auth/me", as: NamePayload.self).name
    }

    public func logout() async throws {
        try await command("auth/logout")
    }

    public func serverVersion() async throws -> String? {
        try await get("updates/version", as: VersionPayload.self).version
    }

    // MARK: Printers

    public func printers() async throws -> [Printer] {
        try await list("printers/")
    }

    public func status(of printer: Int) async throws -> PrinterStatus {
        try await get("printers/\(printer)/status", as: StatusPayload.self).status
    }

    public func pause(_ printer: Int) async throws {
        try await command("printers/\(printer)/print/pause")
    }

    public func resume(_ printer: Int) async throws {
        try await command("printers/\(printer)/print/resume")
    }

    public func stop(_ printer: Int) async throws {
        try await command("printers/\(printer)/print/stop")
    }

    public func setLight(_ isOn: Bool, printer: Int) async throws {
        try await command("printers/\(printer)/chamber-light", ["on": String(isOn)])
    }

    public func setSpeed(_ speed: PrintSpeed, printer: Int) async throws {
        try await command("printers/\(printer)/print-speed", ["mode": String(speed.rawValue)])
    }

    public func setNozzle(_ target: Int, printer: Int) async throws {
        try await command("printers/\(printer)/temperature/nozzle", ["target": String(target)])
    }

    public func setBed(_ target: Int, printer: Int) async throws {
        try await command("printers/\(printer)/temperature/bed", ["target": String(target)])
    }

    public func clearPlate(_ printer: Int) async throws {
        try await command("printers/\(printer)/clear-plate")
    }

    public func clearProblems(_ printer: Int) async throws {
        try await command("printers/\(printer)/hms/clear")
    }

    // MARK: Queue

    /// The items that wait or print, in the order of the server.
    public func queue() async throws -> [QueueItem] {
        try await list("queue/", as: QueueItem.self)
            .filter { $0.status != .other }
            .sorted { left, right in
                let ranks = (left.status == .printing ? 0 : 1, right.status == .printing ? 0 : 1)
                return (ranks.0, left.position, left.id) < (ranks.1, right.position, right.id)
            }
    }

    public func startQueueItem(_ id: Int) async throws {
        try await command("queue/\(id)/start")
    }

    public func removeQueueItem(_ id: Int) async throws {
        _ = try await call("DELETE", "queue/\(id)")
    }

    public func reorderQueue(_ positions: [(id: Int, position: Int)]) async throws {
        let items = positions.map { ["id": $0.id, "position": $0.position] }
        _ = try await call("POST", "queue/reorder", body: ["items": items])
    }

    // MARK: Archive

    public func archive(limit: Int, offset: Int) async throws -> [ArchivedPrint] {
        try await list("archives/", ["limit": String(limit), "offset": String(offset)])
    }

    public func searchArchive(_ text: String, limit: Int, offset: Int) async throws -> [ArchivedPrint] {
        try await list("archives/search", ["q": text, "limit": String(limit), "offset": String(offset)])
    }

    public func setFavorite(_ isFavorite: Bool, print id: Int) async throws -> ArchivedPrint {
        try await decode(
            ArchivedPrint.self, from: call("PATCH", "archives/\(id)", body: ["is_favorite": isFavorite]),
        )
    }

    /// Adds an old print to the queue. The server starts it when the printer is free.
    public func printAgain(_ id: Int, printer: Int) async throws {
        _ = try await call("POST", "queue/", body: ["archive_id": id, "printer_id": printer])
    }

    // MARK: Filament

    public func spools() async throws -> [Spool] {
        try await list("inventory/spools")
    }

    /// The limit for low stock in percent, from the server settings.
    public func lowStockLimit() async throws -> Double? {
        try await get("settings/", as: SettingsPayload.self).lowPercent
    }

    // MARK: Images

    public func archiveImage(_ id: Int) async throws -> Data {
        try await call("GET", "archives/\(id)/thumbnail")
    }

    /// The picture of the print that runs now.
    public func coverImage(printer: Int) async throws -> Data {
        try await call("GET", "printers/\(printer)/cover")
    }

    public func cameraImage(printer: Int) async throws -> Data {
        let path = "printers/\(printer)/camera/snapshot"
        do {
            return try await call("GET", path, cameraQuery(renew: false))
        } catch APIError.unauthorized {
            // The camera token ended. This does not say that the session ended.
            do {
                return try await call("GET", path, cameraQuery(renew: true))
            } catch APIError.unauthorized {
                throw APIError.forbidden
            }
        }
    }

    /// The live camera; nil when the platform has no stream.
    public func cameraStream(printer: Int, framesPerSecond: Int = 10) async throws
        -> AsyncThrowingStream<Data, any Error>?
    {
        var query = try await cameraQuery(renew: true)
        query["fps"] = String(framesPerSecond)
        return try transport.imageStream(request("GET", "printers/\(printer)/camera/stream", query))
    }

    /// A password session needs a separate token for the camera. An API key goes in the header.
    private func cameraQuery(renew: Bool) async throws -> [String: String] {
        guard case .token = credential else { return [:] }
        if !renew, let token = await cameraToken.value {
            return ["token": token]
        }
        let token = try await decode(TokenPayload.self, from: call("POST", "printers/camera/stream-token")).token
        await cameraToken.set(token)
        return ["token": token]
    }

    // MARK: Live messages

    public func events() async throws -> AsyncThrowingStream<ServerEvent, any Error> {
        var query: [String: String] = [:]
        if credential != .none {
            query["token"] = try await decode(TokenPayload.self, from: call("POST", "auth/ws-token")).token
        }
        guard var parts = try URLComponents(url: url("ws", query), resolvingAgainstBaseURL: false) else {
            throw APIError.badAnswer
        }
        parts.scheme = parts.scheme == "https" ? "wss" : "ws"
        guard let url = parts.url else { throw APIError.badAnswer }
        let messages = transport.webSocket(url)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await text in messages {
                        continuation.yield(ServerEvent(text: text))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: APIError(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Requests

    private func url(_ path: String, _ query: [String: String]) throws -> URL {
        guard var parts = URLComponents(string: address.text + "/api/v1/" + path) else { throw APIError.badAnswer }
        if !query.isEmpty {
            parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            // The server reads a plus sign as a space.
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = parts.url else { throw APIError.badAnswer }
        return url
    }

    private func request(
        _ method: String, _ path: String, _ query: [String: String] = [:], body: (any Encodable & Sendable)? = nil,
    ) throws -> HTTPRequest {
        var request = try HTTPRequest(method: method, url: url(path, query), headers: ["Accept": "application/json"])
        switch credential {
        case .none: break
        case let .token(token): request.headers["Authorization"] = "Bearer \(token)"
        case let .apiKey(key): request.headers["X-API-Key"] = key
        }
        if let body {
            request.headers["Content-Type"] = "application/json"
            request.body = try JSONEncoder().encode(body)
        }
        return request
    }

    private func call(
        _ method: String, _ path: String, _ query: [String: String] = [:], body: (any Encodable & Sendable)? = nil,
    ) async throws -> Data {
        try await exchange(request(method, path, query, body: body)).body
    }

    private func exchange(_ request: HTTPRequest) async throws -> HTTPResponse {
        let response: HTTPResponse
        do {
            response = try await transport.send(request)
        } catch {
            throw APIError(error)
        }
        switch response.status {
        case 200 ..< 300: return response
        case 401:
            if !request.url.path().contains("/camera/") {
                onSessionEnd?()
            }
            throw APIError.unauthorized
        case 403: throw APIError.forbidden
        default: throw APIError.rejected(status: response.status, message: Self.reason(response.body))
        }
    }

    /// The reason is a text, an object with a message, or a list of incorrect fields.
    static func reason(_ body: Data) -> String? {
        struct Detail: Decodable {
            let text: String?

            init(from decoder: any Decoder) throws {
                if let text = try? decoder.singleValueContainer().decode(String.self) {
                    self.text = text
                } else if let list = try? decoder.singleValueContainer().decode([Detail].self) {
                    text = list.first?.text
                } else {
                    let source = try LenientContainer(decoder)
                    text = source.string("message") ?? source.string("msg") ?? source.string("detail")
                }
            }
        }
        struct Failure: Decodable {
            let detail: Detail
        }
        return (try? JSONDecoder().decode(Failure.self, from: body))?.detail.text
    }

    private func command(_ path: String, _ query: [String: String] = [:]) async throws {
        _ = try await call("POST", path, query)
    }

    private func get<Value: Decodable>(_ path: String, as _: Value.Type = Value.self) async throws -> Value {
        try await decode(Value.self, from: call("GET", path))
    }

    private func list<Value: Decodable>(
        _ path: String, _ query: [String: String] = [:], as _: Value.Type = Value.self,
    ) async throws -> [Value] {
        try await decode(LenientList<Value>.self, from: call("GET", path, query)).items
    }

    private func decode<Value: Decodable>(_: Value.Type, from data: Data) throws -> Value {
        do {
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            throw APIError.badAnswer
        }
    }
}

private actor CameraToken {
    private(set) var value: String?

    func set(_ token: String) {
        value = token
    }
}
