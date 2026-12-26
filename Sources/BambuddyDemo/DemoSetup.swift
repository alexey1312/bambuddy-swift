import BambuddyAPI
import Foundation

/// A person who signs in next to an API key.
public struct DemoAccount: Sendable {
    public var username = "admin"
    public var password = "demo-password"
    public var code: String?
    /// The account can add a printer.
    public var isAdministrator = true

    static let rights = ["printers:read", "printers:control"]
    static let administratorRights = rights + ["printers:create", "discovery:scan"]
}

/// The network around the simulated server.
public struct DemoNetwork: Sendable {
    public enum Answer: Sendable {
        case works, noFiles, closed, wrongCode, unclear
    }

    public struct Device: Sendable {
        var name, address, serial, model: String

        public init(name: String, address: String, serial: String, model: String) {
            self.name = name
            self.address = address
            self.serial = serial
            self.model = model
        }
    }

    public var isContainer = false
    public var subnets = ["172.18.0.0/16", "192.168.1.0/24"]
    public var devices = [
        Device(name: "Garage", address: "192.168.1.40", serial: "00M00A000000040", model: "O1S"),
        Device(name: "Printer at 192.168.1.58", address: "192.168.1.58", serial: "unknown-192-168-1-58", model: ""),
        Device(name: "Workshop", address: "192.168.1.31", serial: "00M00A000000001", model: "BL-P001"),
    ]
    public var answer = Answer.works
    /// The server saves the printer, but its answer does not arrive.
    public var losesAnswer = false
    /// The time for a check and for a new printer. The demo in the app shows this work.
    public var checkSeconds = 0.0
    var searchStart: Date?

    public init(checkSeconds: Double = 0) {
        self.checkSeconds = checkSeconds
    }

    func isWork(_ method: String, _ path: String) -> Bool {
        method == "POST" && ["printers/", "printers/diagnostic"].contains(path)
    }

    static let speed = 64.0
    static let total = 254

    /// The scan starts one second after the answer.
    func scanned(at now: Date) -> Int? {
        guard let searchStart else { return nil }
        let seconds = now.timeIntervalSince(searchStart) - 1
        return seconds < 0 ? nil : min(Int(seconds * Self.speed), Self.total)
    }
}

extension DemoPrinter {
    var address: String {
        "192.168.1.\(30 + id)"
    }
}

extension DemoServer {
    public func setAccount(_ change: @Sendable (inout DemoAccount) -> Void) {
        change(&account)
    }

    public func setNetwork(_ change: @Sendable (inout DemoNetwork) -> Void) {
        change(&network)
    }

    /// The server knows the session of an earlier start of the app.
    public func adopt(token: String) {
        tokens.insert(token)
    }

    /// The server forgets the account. The API key stays.
    public func endAccountSessions() {
        tokens = []
    }

    // MARK: Access

    private var signIn: (username: String, password: String, code: String?)? {
        switch access {
        case .open: nil
        case let .password(username, password, code): (username, password, code)
        case .apiKey: (account.username, account.password, account.code)
        }
    }

    func me(_ entry: Entry) -> HTTPResponse {
        guard access != .open else { return Self.error(401, "Authentication required") }
        let isKey = entry.headers["X-API-Key"] != nil
        return Self.json([
            "id": 1, "username": isKey ? "maker" : signIn?.username ?? "maker",
            "permissions": !isKey && account.isAdministrator ? DemoAccount.administratorRights : DemoAccount.rights,
        ])
    }

    func adminRefusal(_ entry: Entry, hasRight: Bool) -> HTTPResponse? {
        let needsRight = entry.path.hasPrefix("discovery/")
            || entry.method == "POST" && ["printers/", "printers/diagnostic"].contains(entry.path)
        return needsRight && !hasRight ? Self.error(403, "Missing permission") : nil
    }

    func newToken(_ kind: String) -> String {
        serial += 1
        return "\(kind)-\(serial)"
    }

    func login(_ entry: Entry) -> HTTPResponse {
        guard let (username, password, code) = signIn,
              let body = entry.json, body["username"] as? String == username, body["password"] as? String == password
        else { return Self.error(401, "Incorrect username or password") }
        guard code == nil else {
            var response = Self.json([
                "access_token": NSNull(), "requires_2fa": true, "pre_auth_token": "ticket",
                "two_fa_methods": ["totp", "backup"],
            ])
            response.cookie = "2fa_challenge=challenge; HttpOnly; Path=/api/v1/auth/2fa"
            return response
        }
        return session()
    }

    func verify(_ entry: Entry) -> HTTPResponse {
        guard let code = signIn?.code, let body = entry.json,
              body["pre_auth_token"] as? String == "ticket",
              entry.headers["Cookie"] == "2fa_challenge=challenge",
              body["code"] as? String == code
        else { return Self.error(401, "Invalid code") }
        return session()
    }

    func session() -> HTTPResponse {
        let token = newToken("session")
        tokens.insert(token)
        return Self.json(["access_token": token, "token_type": "bearer", "requires_2fa": false])
    }

    func auth(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        switch parts.last {
        case "login": return login(entry)
        case "verify": return verify(entry)
        case "ws-token": return Self.json(["token": newToken("ws")])
        case "media-token":
            let token = newToken("media")
            // The real server gives a token to an API key too, and then refuses it.
            if entry.headers["X-API-Key"] == nil {
                mediaTokens.insert(token)
            }
            return Self.json(["token": token])
        case "logout":
            tokens = []
            return Self.json(["message": "ok"])
        default: return Self.error(404, "Not found")
        }
    }

    // MARK: New printer

    func discoveryRoute(_ entry: Entry) -> HTTPResponse {
        let time = now()
        switch entry.path {
        case "discovery/info":
            return Self.json([
                "is_docker": network.isContainer, "ssdp_running": false, "scan_running": false,
                "subnets": network.subnets,
            ])
        case "discovery/scan", "discovery/start": network.searchStart = time
        case "discovery/scan/stop", "discovery/stop": network.searchStart = nil
        case "discovery/printers":
            // One more printer answers in each second.
            let count = Int(network.searchStart.map { time.timeIntervalSince($0) } ?? 0)
            return Self.json(network.devices.prefix(count).map {
                [
                    "name": $0.name, "ip_address": $0.address, "serial": $0.serial,
                    "model": $0.model.isEmpty ? NSNull() : $0.model,
                ] as JSON
            })
        default: break
        }
        let scanned = network.scanned(at: time)
        return Self.json([
            "running": scanned.map { $0 < DemoNetwork.total } ?? false, "scanned": scanned ?? 0,
            "total": scanned == nil ? 0 : DemoNetwork.total,
        ])
    }

    func newPrinterRoute(_ entry: Entry) -> HTTPResponse {
        guard let body = entry.json else { return Self.error(422, "Invalid values") }
        if entry.path == "printers/diagnostic" {
            return Self.json(["overall": "ok", "checks": checks])
        }
        guard let serial = body["serial_number"] as? String, let name = body["name"] as? String else {
            return Self.error(422, "Invalid values")
        }
        guard !printers.contains(where: { $0.serial == serial }) else {
            return Self.error(400, "Printer with this serial number already exists")
        }
        var printer = DemoPrinter(
            id: (printers.map(\.id).max() ?? 0) + 1, name: name, model: body["model"] as? String ?? "",
            activity: .idle, since: now(),
        )
        printer.newSerial = serial
        printers.append(printer)
        return network.losesAnswer ? Self.error(504, "Gateway timeout") : Self.json(printer.settings)
    }

    private var checks: [JSON] {
        func check(_ id: String, _ status: String, _ reason: String? = nil) -> JSON {
            ["id": id, "status": status, "params": reason.map { ["reason": $0] } ?? [:]]
        }
        let isClosed = network.answer == .closed
        return [
            check("port_mqtt", isClosed ? "fail" : "pass"),
            check("port_ftps", isClosed || network.answer == .noFiles ? "warn" : "pass"),
            check("port_rtsps", isClosed ? "warn" : "pass"),
            check(
                "mqtt_auth",
                isClosed ? "skip" : [.wrongCode, .unclear].contains(network.answer) ? "fail" : "pass",
                network.answer == .wrongCode ? "auth_rejected" : nil,
            ),
        ]
    }
}
