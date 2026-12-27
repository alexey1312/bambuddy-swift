import BambuddyAPI
import Foundation

/// A simulated Bambuddy server behind the transport protocol.
///
/// The demo of the app and the behavior tests use it. It gives JSON with the field names of the real server,
/// so the client, the decoder and the screens work in the same way as with a real one. It sends no network request.
public actor DemoServer: BambuddyTransport {
    public enum Access: Equatable, Sendable {
        case open
        case password(username: String, password: String, code: String?)
        case apiKey(String)
    }

    /// One request, for the checks of a test.
    public struct Entry: Equatable, Sendable {
        public let method: String
        public let host: String
        public let path: String
        public let query: [String: String]
        public let headers: [String: String]
        public let body: Data?
    }

    typealias JSON = [String: Any]

    let now: @Sendable () -> Date
    let sleep: @Sendable (Double) async throws -> Void

    var access: Access = .open
    var tokens: Set<String> = []
    private var cameraTokens: Set<String> = []
    var mediaTokens: Set<String> = []
    var serial = 0
    var account = DemoAccount()
    var network = DemoNetwork()
    private var failures: [String: (status: Int, body: String)] = [:]
    private var isOffline = false
    private var hasSocket = true
    private var ignoresCommands = false
    private var sockets: [Int: AsyncThrowingStream<String, any Error>.Continuation] = [:]
    public private(set) var log: [Entry] = []

    var printers: [DemoPrinter]
    private var webhooks = 0
    var care = DemoCare()
    var plan = DemoPlan()
    var watch = DemoWatch()
    var queue: [DemoJob]
    var todo = DemoTodo()
    var archive: [DemoPrint]
    var spools: [JSON]
    var places = DemoPlace.start
    var usesSpoolman = false
    var firmware = DemoFirmware()
    var maker: DemoMaker
    var projects: DemoProjects
    var inbox: DemoInbox
    var upload = DemoUpload()
    /// The file of the upload that the server answers now.
    var incoming: (name: String, content: DemoUpload.Content)?

    public init(
        now: @escaping @Sendable () -> Date = { Date() },
        sleep: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
        network: DemoNetwork = DemoNetwork(),
    ) {
        self.network = network
        self.now = now
        self.sleep = sleep
        let content = DemoContent(start: now())
        printers = content.printers
        queue = content.queue
        archive = content.archive
        projects = DemoProjects(start: now(), archive: content.archive)
        spools = DemoContent.spools
        maker = DemoMaker(start: now())
        inbox = DemoInbox(start: now())
    }

    // MARK: Control of a test

    public func setAccess(_ access: Access) {
        self.access = access
    }

    public func setVideo(_ video: Data?, print id: Int) {
        guard let index = archive.firstIndex(where: { $0.id == id }) else { return }
        archive[index].video = video
    }

    /// Makes each request to this path fail until `heal`. The path has no query, for example `queue/7/start`.
    public func fail(_ path: String, status: Int, body: String = #"{"detail":"Simulated failure"}"#) {
        failures[path] = (status, body)
    }

    public func heal() {
        failures = [:]
        isOffline = false
        hasSocket = true
    }

    public func setOffline(_ isOffline: Bool) {
        self.isOffline = isOffline
        if isOffline {
            closeSockets()
        }
    }

    public func setSocketAvailable(_ isAvailable: Bool) {
        hasSocket = isAvailable
        if !isAvailable {
            closeSockets()
        }
    }

    /// The server accepts commands, but the printers do nothing.
    public func setIgnoresCommands(_ ignores: Bool) {
        ignoresCommands = ignores
    }

    public func endSessions() {
        tokens = []
        cameraTokens = []
        access = .password(username: "changed", password: "changed", code: nil)
    }

    public func endCameraTokens() {
        cameraTokens = []
    }

    public var openSockets: Int {
        sockets.count
    }

    public func removeAllPrinters() {
        printers = []
    }

    /// Changes a printer and sends the message of the WebSocket.
    /// After a silent change, the app gets no message.
    public func change(
        printer id: Int, isSilent: Bool = false, _ change: @Sendable (inout DemoPrinter) -> Void,
    ) {
        guard let index = printers.firstIndex(where: { $0.id == id }) else { return }
        change(&printers[index])
        if !isSilent {
            broadcast(printer: printers[index])
        }
    }

    public func broadcast(_ text: String) {
        for socket in sockets.values {
            socket.yield(text)
        }
    }

    // MARK: Transport

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let parts = URLComponents(url: request.url, resolvingAgainstBaseURL: false)
        let path = String((parts?.path ?? "").dropFirst("/api/v1/".count))
        var query: [String: String] = [:]
        for item in parts?.queryItems ?? [] {
            query[item.name] = item.value
        }
        let entry = Entry(
            method: request.method, host: parts?.host ?? "", path: path, query: query, headers: request.headers,
            body: request.body,
        )
        log.append(entry)
        if isOffline {
            throw URLError(.cannotConnectToHost)
        }
        if let failure = failures[path] {
            return HTTPResponse(status: failure.status, body: Data(failure.body.utf8))
        }
        if let refusal = refusal(entry) {
            return refusal
        }
        if network.checkSeconds > 0, network.isWork(entry.method, entry.path) {
            try await sleep(network.checkSeconds)
        }
        advance()
        return answer(entry)
    }

    public nonisolated func webSocket(_ url: URL) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task { await self.open(continuation, url) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public nonisolated func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
        nil
    }

    // MARK: Access

    private func refusal(_ entry: Entry) -> HTTPResponse? {
        guard access != .open, !entry.path.hasPrefix("auth/status"), !entry.path.hasPrefix("auth/login"),
              !entry.path.hasPrefix("auth/2fa"), entry.path != "updates/version"
        else { return nil }
        if entry.path.contains("/camera/"), let token = entry.query["token"] {
            return cameraTokens.contains(token) ? nil : Self.error(401, "Valid camera stream token required")
        }
        if entry.path.hasSuffix("/timelapse"), let token = entry.query["token"] {
            return mediaTokens.contains(token) ? nil : Self.error(401, "Invalid media token")
        }
        if case let .apiKey(key) = access, entry.headers["X-API-Key"] == key {
            return adminRefusal(entry, hasRight: false)
        }
        if entry.path.contains("/camera/"), !entry.path.hasSuffix("stream-token") {
            return Self.error(401, "Valid camera stream token required")
        }
        let token = entry.headers["Authorization"]?.dropFirst("Bearer ".count).description ?? ""
        guard tokens.contains(token) else { return Self.error(401, "Could not validate credentials") }
        return adminRefusal(entry, hasRight: account.isAdministrator)
    }

    // MARK: Routes

    private func answer(_ entry: Entry) -> HTTPResponse {
        let parts = entry.path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        switch (entry.method, parts.first) {
        case ("GET", "auth") where parts.last == "status":
            return Self.json(["auth_enabled": access != .open, "requires_setup": false])
        case ("POST", "auth"): return auth(entry, parts)
        case ("GET", "auth"): return me(entry)
        case (_, "discovery"): return discoveryRoute(entry)
        case ("POST", "printers") where parts.count == 2: return newPrinterRoute(entry)
        case ("GET", "updates"): return Self.json(["version": "1.4.1"])
        case ("GET", "settings"): return Self.json([
                "low_stock_threshold": 20.0, "use_slicer_api": maker.hasSlicer, "currency": "EUR",
                "spoolman_enabled": usesSpoolman, "check_printer_firmware": firmware.isChecked,
                "default_timelapse": false, "default_bed_levelling": "auto", "default_flow_cali": "auto",
                "default_vibration_cali": true, "default_layer_inspect": false, "default_nozzle_offset_cali": "auto",
            ])
        case (_, "printers"): return printerRoute(entry, parts)
        case (_, "queue"): return queueRoute(entry, parts)
        case (_, "archives"): return archiveRoute(entry, parts)
        case (_, "projects"): return projectRoute(entry, parts)
        case (_, "inventory"): return spoolRoute(entry, parts)
        case (_, "maintenance"): return careRoute(entry, parts)
        case (_, "scheduled-dryings"): return dryingRoute(entry, parts)
        case (_, "smart-plugs"): return plugRoute(entry, parts)
        case (_, "makerworld"): return makerRoute(entry, parts)
        case ("POST", "cloud"): return cloudRoute(entry, parts)
        case (_, "library"): return libraryRoute(entry, parts)
        case ("GET", "virtual-printers"): return inboxRoute()
        case (_, "pending-uploads"): return uploadRoute(entry, parts)
        case (_, "notifications"): return notificationRoute(entry, parts)
        case ("GET", "slice-jobs"): return sliceJobRoute(parts)
        case ("GET", "obico"): return watchRoute(parts)
        case ("GET", "firmware"):
            guard let printer = printers.first(where: { String($0.id) == parts.last }) else {
                return Self.error(404, "Printer not found")
            }
            return Self.json(firmware.json(printer: printer))
        case ("GET", "slicer"): return Self.json(DemoMaker.presets)
        default: return Self.error(404, "Not found")
        }
    }

    private func notificationRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        switch (entry.method, parts.count) {
        case ("POST", 2) where parts[1].isEmpty:
            webhooks += 1
            return Self.json(["id": webhooks])
        case ("POST", 3) where parts[2] == "test": return Self.json(["success": true])
        case ("PATCH", 2): return Self.json(["id": Int(parts[1]) ?? 0])
        case ("DELETE", 2): return Self.json(["message": "ok"])
        default: return Self.error(404, "Not found")
        }
    }

    private func printerRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        if entry.path == "printers/" {
            return Self.json(printers.map(\.settings))
        }
        if entry.path == "printers/camera/stream-token" {
            let token = newToken("camera")
            cameraTokens.insert(token)
            return Self.json(["token": token])
        }
        guard parts.count >= 3, let id = Int(parts[1]), let index = printers.firstIndex(where: { $0.id == id }) else {
            return Self.error(404, "Printer not found")
        }
        if entry.method == "GET" {
            switch parts.dropFirst(2).joined(separator: "/") {
            case "status": return Self.json(printers[index].status(at: now()))
            case "camera/snapshot": return HTTPResponse(status: 200, body: printers[index].cameraImage(at: now()))
            case "print/objects": return Self.json(printers[index].objectList)
            case "ams/0/drying-plan", "ams/32/drying-plan":
                return Self.json(["temp": 55, "hours": 12, "inlet_safe_temp": 50, "pull_out_slots": [0]])
            case "cover":
                guard let job = printers[index].job else { return Self.error(404, "No cover image") }
                return HTTPResponse(status: 200, body: DemoPictures.model(job.shape))
            default: return Self.error(404, "Not found")
            }
        }
        if parts.last == "skip-objects", let body = entry.body {
            let numbers = (try? JSONDecoder().decode([Int].self, from: body)) ?? []
            printers[index].skipped.formUnion(numbers)
        }
        if !ignoresCommands {
            printers[index].perform(parts.dropFirst(2), entry.query, entry.body, at: now())
            broadcast(printer: printers[index])
        }
        return Self.json(["success": true])
    }

    private func queueRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        switch (entry.method, parts.count) {
        case ("GET", 2) where parts[1] == "todo":
            return readTodo()
        case ("GET", _):
            return Self.json(queueJSON())
        case ("POST", 4) where parts[3] == "resume":
            return resume(parts[2])
        case ("POST", 2) where parts[1].isEmpty:
            return newQueueItem(entry)
        case ("POST", 2) where parts[1] == "reorder":
            for item in entry.json?["items"] as? [JSON] ?? [] {
                if let index = queue.firstIndex(where: { $0.id == item["id"] as? Int }) {
                    queue[index].position = item["position"] as? Int ?? queue[index].position
                }
            }
            return Self.json(["message": "ok"])
        case ("POST", 3) where parts[2] == "start":
            guard let index = queue.firstIndex(where: { $0.id == Int(parts[1]) }) else {
                return Self.error(404, "Queue item not found")
            }
            guard !queue[index].lacksFilament else {
                var refusal = Self.json(["detail": [
                    "code": "insufficient_filament", "message": "Not enough filament on the spool",
                ]])
                refusal.status = 409
                return refusal
            }
            queue[index].needsManualStart = false
            return Self.json(["message": "ok"])
        case ("DELETE", 2):
            queue.removeAll { $0.id == Int(parts[1]) }
            return Self.json(["deleted": true])
        default:
            return Self.error(404, "Not found")
        }
    }

    func appendJob(_ object: DemoObject, printer: Int? = nil, archive: Int? = nil, file: Int? = nil) -> DemoJob {
        serial += 1
        let job = DemoJob(
            id: 1000 + serial, printer: printer, archive: archive, file: file, job: object,
            position: (queue.map(\.position).max() ?? 0) + 1,
        )
        queue.append(job)
        broadcast(#"{"type":"queue_item_added"}"#)
        return job
    }

    private func queueJSON() -> [JSON] {
        let running: [JSON] = printers.compactMap { printer in
            guard let job = printer.job, [.printing, .paused].contains(printer.activity) else { return nil }
            return DemoJob(id: 900 + printer.id, printer: printer.id, archive: nil, job: job, position: 0)
                .json(status: "printing", printerName: printer.name)
        }
        return running + queue.map { item in
            item.json(status: "pending", printerName: printers.first { $0.id == item.printer }?.name)
        }
    }

    private func archiveRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        if entry.path == "archives/slim" {
            return Self.json(archive.map(\.run))
        }
        if entry.path == "archives/" || entry.path == "archives/search" {
            let text = entry.query["q"]?.lowercased() ?? ""
            let found = archive.filter { text.isEmpty || $0.job.name.lowercased().contains(text) }
            let page = found.dropFirst(Int(entry.query["offset"] ?? "") ?? 0)
                .prefix(Int(entry.query["limit"] ?? "") ?? 50)
            return Self.json(page.map(archiveJSON))
        }
        guard let index = archive.firstIndex(where: { $0.id == Int(parts[1]) }) else {
            return Self.error(404, "Archive not found")
        }
        if let answer = plateRoute(entry, archive[index].job, parts) {
            return answer
        }
        if parts.last == "timelapse" {
            guard let video = archive[index].video else { return Self.error(404, "Timelapse not found") }
            return HTTPResponse(status: 200, body: video)
        }
        if parts.last == "thumbnail" {
            return HTTPResponse(status: 200, body: DemoPictures.model(archive[index].job.shape))
        }
        if entry.method == "PATCH", let isFavorite = entry.json?["is_favorite"] as? Bool {
            archive[index].isFavorite = isFavorite
        }
        return Self.json(archiveJSON(archive[index]))
    }

    // MARK: Time

    /// Finishes the prints that reached their end.
    private func advance() {
        for index in printers.indices where printers[index].finishIfDone(at: now()) {
            broadcast(printer: printers[index])
        }
    }

    // MARK: WebSocket

    private func open(_ continuation: AsyncThrowingStream<String, any Error>.Continuation, _: URL) async {
        guard hasSocket, !isOffline, !Task.isCancelled else {
            continuation.finish(throwing: URLError(.networkConnectionLost))
            return
        }
        serial += 1
        let id = serial
        sockets[id] = continuation
        for printer in printers {
            continuation.yield(message(printer))
        }
        while await (try? sleep(3)) != nil, sockets[id] != nil {
            advance()
            for printer in printers where printer.isBusy(at: now()) {
                continuation.yield(message(printer))
            }
        }
        sockets[id] = nil
        continuation.finish()
    }

    private func closeSockets() {
        for socket in sockets.values {
            socket.finish(throwing: URLError(.networkConnectionLost))
        }
        sockets = [:]
    }

    private func broadcast(printer: DemoPrinter) {
        broadcast(message(printer))
    }

    private func message(_ printer: DemoPrinter) -> String {
        var data = printer.status(at: now())
        // The message of the real server has no identity in its data.
        data["id"] = nil
        data["name"] = nil
        // The real server sends the checks only in the answer to a request.
        data["print_options"] = nil
        let body = Self.json(["type": "printer_status", "printer_id": printer.id, "data": data]).body
        return String(decoding: body, as: UTF8.self)
    }

    // MARK: JSON

    static func json(_ value: Any) -> HTTPResponse {
        HTTPResponse(status: 200, body: (try? JSONSerialization.data(withJSONObject: value)) ?? Data())
    }

    static func error(_ status: Int, _ detail: String) -> HTTPResponse {
        var response = json(["detail": detail])
        response.status = status
        return response
    }
}

extension DemoServer.Entry {
    var json: DemoServer.JSON? {
        body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? DemoServer.JSON }
    }
}
