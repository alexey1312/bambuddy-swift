import Foundation

/// A text that must not be in a log, in an error or in a description.
public struct Secret: Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var value: String

    public init(_ value: String = "") {
        self.value = value
    }

    public var isEmpty: Bool {
        value.isEmpty
    }

    public var description: String {
        isEmpty ? "empty" : "hidden"
    }

    public var debugDescription: String {
        description
    }

    public var customMirror: Mirror {
        Mirror(self, children: [])
    }
}

/// A part of an IPv4 network that the server can scan.
public struct Subnet: Equatable, Sendable {
    /// The server reads 1024 addresses at most.
    static let largest = 22

    public let text: String

    public init?(_ text: String) {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, Self.numbers(String(parts[0])) != nil, let size = Int(parts[1]),
              (Self.largest ... 32).contains(size)
        else { return nil }
        self.text = "\(parts[0])/\(size)"
    }

    /// The network of the server address, then a network of the server that is not a network of a container.
    public static func suggestion(for address: ServerAddress, networks: [String]) -> Subnet? {
        if let numbers = numbers(address.host), isHome(numbers) || isContainer(numbers) {
            return Subnet("\(numbers[0]).\(numbers[1]).\(numbers[2]).0/24")
        }
        return networks.lazy.compactMap(Subnet.init).first {
            numbers(String($0.text.prefix { $0 != "/" })).map(isHome) ?? false
        }
    }

    private static func isHome(_ numbers: [Int]) -> Bool {
        numbers[0] == 10 || numbers[0] == 192 && numbers[1] == 168
    }

    /// Docker takes its networks from this range.
    private static func isContainer(_ numbers: [Int]) -> Bool {
        numbers[0] == 172 && (16 ... 31).contains(numbers[1])
    }

    static func numbers(_ text: String) -> [Int]? {
        let numbers = text.split(separator: ".", omittingEmptySubsequences: false).compactMap { part in
            part.allSatisfy(\.isASCII) ? UInt8(part).map(Int.init) : nil
        }
        return numbers.count == 4 && text.split(separator: ".").count == 4 ? numbers : nil
    }
}

/// How the server searches for printers.
public struct SearchPlace: Equatable, Sendable {
    /// The messages of a printer do not reach a server in a container, so it scans a subnet.
    public var isContainer: Bool
    public var networks: [String]

    public init(isContainer: Bool, networks: [String]) {
        self.isContainer = isContainer
        self.networks = networks
    }
}

public struct SearchProgress: Equatable, Sendable {
    public var isRunning: Bool
    public var scanned: Int
    public var total: Int
}

/// A printer in the network that the server found.
public struct FoundPrinter: Equatable, Sendable, Identifiable {
    public var name: String
    public var address: String
    /// nil when the printer did not tell its number.
    public var serial: String?
    public var model: String?
    /// The server already has a printer with this address.
    public var isAdded = false

    public var id: String {
        address
    }

    /// The server writes the address into the name of a printer that did not tell its own.
    public var hasName: Bool {
        !name.isEmpty && !name.contains(address)
    }
}

/// A printer of the server, only to find a printer that it already has.
public struct KnownPrinter: Equatable, Sendable {
    public var id: Int
    public var address: String?
    public var serial: String?
}

/// The values of a new printer. The code goes only into the body of a request.
public struct NewPrinter: Equatable, Sendable {
    public var name: String
    public var address: String
    public var serial: String
    public var code: Secret
    public var model: String?

    public init(name: String, address: String, serial: String, code: Secret, model: String? = nil) {
        self.name = name
        self.address = address
        self.serial = serial
        self.code = code
        self.model = model
    }
}

/// What the server found out about the connection to a new printer.
public struct PrinterCheck: Equatable, Sendable {
    public enum Problem: Sendable {
        /// The printer does not answer at this address.
        case noAnswer
        case wrongCode
        /// The printer answers, but the connection fails without a reason.
        case unclear
    }

    public enum Warning: String, Codable, Sendable {
        case files, camera
    }

    public var problem: Problem?
    public var warnings: [Warning] = []
}

public extension BambuddyClient {
    func searchPlace() async throws -> SearchPlace {
        try await get("discovery/info", as: PlacePayload.self).place
    }

    /// The answer comes before the scan starts.
    func startScan(_ subnet: Subnet) async throws {
        _ = try await call("POST", "discovery/scan", body: ["subnet": subnet.text])
    }

    func scanProgress() async throws -> SearchProgress {
        try await get("discovery/scan/status", as: ProgressPayload.self).progress
    }

    /// Listens to the messages of the printers in the network of the server.
    func startListening(seconds: Int) async throws {
        try await command("discovery/start", ["duration": String(seconds)])
    }

    func stopSearch(isScan: Bool) async throws {
        try await command(isScan ? "discovery/scan/stop" : "discovery/stop")
    }

    func foundPrinters() async throws -> [FoundPrinter] {
        try await list("discovery/printers", as: FoundPayload.self).map(\.printer)
    }

    func knownPrinters() async throws -> [KnownPrinter] {
        try await list("printers/", as: KnownPayload.self).map(\.printer)
    }

    /// The server tries the ports and the code of the printer. This takes up to 15 seconds.
    func check(_ printer: NewPrinter) async throws -> PrinterCheck {
        var request = try request("POST", "printers/diagnostic", body: [
            "ip_address": printer.address, "serial_number": printer.serial, "access_code": printer.code.value,
        ])
        request.isSlow = true
        return try await decode(CheckPayload.self, from: exchange(request).body).check(model: printer.model)
    }

    /// Gives the number of the new printer.
    func create(_ printer: NewPrinter) async throws -> Int {
        var body = [
            "name": printer.name, "ip_address": printer.address, "serial_number": printer.serial,
            "access_code": printer.code.value,
        ]
        body["model"] = printer.model
        var request = try request("POST", "printers/", body: body)
        request.isSlow = true
        return try await decode(KnownPayload.self, from: exchange(request).body).printer.id
    }
}

// MARK: Answers

private struct PlacePayload: Decodable {
    let place: SearchPlace

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        place = SearchPlace(
            isContainer: source.bool("is_docker") ?? false, networks: source.list("subnets", String.self),
        )
    }
}

private struct ProgressPayload: Decodable {
    let progress: SearchProgress

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        progress = SearchProgress(
            isRunning: source.bool("running") ?? false, scanned: source.int("scanned") ?? 0,
            total: source.int("total") ?? 0,
        )
    }
}

private struct FoundPayload: Decodable {
    let printer: FoundPrinter

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        guard let address = source.string("ip_address") else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "address"))
        }
        let serial = source.string("serial")
        printer = FoundPrinter(
            name: source.string("name") ?? address, address: address,
            serial: serial?.lowercased().hasPrefix("unknown-") == true ? nil : serial,
            model: source.string("model").map(PrinterModelName.name),
        )
    }
}

private struct KnownPayload: Decodable {
    let printer: KnownPrinter

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        printer = try KnownPrinter(
            id: source.id(), address: source.string("ip_address"), serial: source.string("serial_number")?.uppercased(),
        )
    }
}

private struct CheckPayload: Decodable {
    struct Item: Decodable {
        let id, status: String
        let reason: String?

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            id = source.string("id") ?? ""
            status = source.string("status") ?? ""
            reason = source.value("params", Parameters.self)?.reason
        }
    }

    struct Parameters: Decodable {
        let reason: String?

        init(from decoder: any Decoder) throws {
            reason = try LenientContainer(decoder).string("reason")
        }
    }

    let items: [Item]

    init(from decoder: any Decoder) throws {
        items = try LenientContainer(decoder).list("checks", Item.self)
    }

    func check(model: String?) -> PrinterCheck {
        func item(_ id: String) -> Item? {
            items.first { $0.id == id }
        }
        var check = PrinterCheck()
        if item("port_mqtt")?.status == "fail" {
            check.problem = .noAnswer
        } else if let login = item("mqtt_auth"), login.status == "fail" {
            check.problem = login.reason == "auth_rejected" ? .wrongCode : .unclear
        }
        if item("port_ftps")?.status == "warn" {
            check.warnings.append(.files)
        }
        // Before the printer exists, the server tests only the camera port that some models have.
        if item("port_rtsps")?.status == "warn", model.map(PrinterModelName.hasStreamPort) ?? false {
            check.warnings.append(.camera)
        }
        return check
    }
}

/// A printer tells the code of its model, not the name.
enum PrinterModelName {
    private static let names = [
        "BL-P001": "X1C", "BL-P002": "X1", "C13": "X1E", "N6": "X2D", "C11": "P1P", "C12": "P1S", "N7": "P2S",
        "N1": "A1 Mini", "N2S": "A1", "O1D": "H2D", "O1E": "H2D Pro", "O1C": "H2C", "O1S": "H2S",
        "O1C2": "H2C", "N9": "A2L", "N10": "H3C", "N11": "P3C",
    ]

    static func name(_ code: String) -> String {
        names[code.uppercased()] ?? code
    }

    static func hasStreamPort(_ model: String) -> Bool {
        ["X1", "X2", "H2", "P2"].contains { model.uppercased().hasPrefix($0) }
    }
}
