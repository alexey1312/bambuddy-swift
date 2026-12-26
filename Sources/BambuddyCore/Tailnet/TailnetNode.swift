import BambuddyAPI
import Foundation
#if canImport(Android)
    import Android
#endif

/// The functions of the library of Tailscale. Each platform loads the library in its own way.
public protocol TailnetLibrary: Sendable {
    /// Starts the device. `folder` has its key. nil is the control server of Tailscale.
    func start(folder: String, control: String?) throws
    func stop()
    /// The answer of the library in JSON.
    func status() throws -> Data
    func proxy() throws -> TailnetProxy
    /// The transport that uses the proxy.
    func transport(through proxy: TailnetProxy) -> any BambuddyTransport
}

/// The library opens a SOCKS5 proxy on the device itself. The user name is "tsnet".
public struct TailnetProxy: Equatable, Sendable {
    public var port: UInt16
    public var password: String
    /// The password for the commands to the library.
    public var key: String

    public init(port: UInt16, password: String, key: String) {
        self.port = port
        self.password = password
        self.key = key
    }
}

/// The app as a device in the Tailscale network of the user. The library runs inside the app and needs no VPN.
public actor TailnetNode: TailnetAccess {
    private struct Status: Decodable {
        var state: String
        var page: String?

        enum CodingKeys: String, CodingKey {
            case state = "BackendState"
            case page = "AuthURL"
        }
    }

    /// The views read the network without a wait.
    private final class Saved: @unchecked Sendable {
        private let lock = NSLock()
        private var value: TailnetNetwork?

        init(_ value: TailnetNetwork?) {
            self.value = value
        }

        var network: TailnetNetwork? {
            get { lock.withLock { value } }
            set { lock.withLock { value = newValue } }
        }
    }

    private let library: any TailnetLibrary
    private let folder: URL
    /// The network that the app belongs to. Version 0.11 saved an empty file for the server of Tailscale.
    private let mark: URL
    private let saved: Saved
    private let pause: Duration

    private var isStarted = false
    private var proxy: (TailnetProxy, any BambuddyTransport)?

    /// `folder` belongs only to the device: the end of the sign-in deletes it.
    public init(library: any TailnetLibrary, folder: URL, pause: Duration = .milliseconds(250)) {
        self.library = library
        self.folder = folder
        self.pause = pause
        mark = folder.appendingPathComponent("joined")
        let data = try? Data(contentsOf: mark)
        saved = Saved(data.map { (try? JSONDecoder().decode(TailnetNetwork.self, from: $0)) ?? TailnetNetwork() })
    }

    public nonisolated var network: TailnetNetwork? {
        saved.network
    }

    private func save(_ network: TailnetNetwork) throws {
        try JSONEncoder().encode(network).write(to: mark, options: .atomic)
        saved.network = network
    }

    public nonisolated func join(host: String, control: URL?) -> AsyncStream<TailnetStatus> {
        AsyncStream { continuation in
            let task = Task {
                await signIn(host, control) { continuation.yield($0) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func signIn(_ host: String, _ control: URL?, _ send: @Sendable (TailnetStatus) -> Void) async {
        do {
            if let network, network.control != control {
                await leave()
            } else if network == nil {
                // An earlier sign-in without an end can belong to a different control server.
                forget()
            }
            try start(control)
            // The page of the sign-in is valid for some minutes.
            for _ in 0 ..< 3600 {
                let status = try status()
                if status.state == "Running" {
                    var joined = network ?? TailnetNetwork(control: control)
                    if !joined.contains(host) {
                        joined.hosts.append(host)
                    }
                    try save(joined)
                    return send(.on)
                }
                if let page = status.page.flatMap(URL.init(string:)), Self.isPage(page, of: control) {
                    send(.needsSignIn(page))
                }
                try await Task.sleep(for: pause)
            }
            send(.failed)
        } catch is CancellationError {
            // The user cancelled.
        } catch {
            send(.failed)
        }
    }

    /// A page without encryption is correct only on the control server of the user.
    private static func isPage(_ page: URL, of control: URL?) -> Bool {
        page.scheme == "https" || page.scheme == "http" && control?.scheme == "http" && page.host() == control?
            .host()
    }

    public func leave() async {
        if let (proxy, _) = try? ready(), let url = URL(string: "http://127.0.0.1:\(proxy.port)/localapi/v0/logout") {
            let password = Data(":\(proxy.key)".utf8).base64EncodedString()
            _ = try? await URLSessionTransport().send(HTTPRequest(
                method: "POST", url: url,
                headers: ["Sec-Tailscale": "localapi", "Authorization": "Basic " + password],
            ))
        }
        forget()
    }

    private func forget() {
        stop()
        try? FileManager.default.removeItem(at: folder)
        saved.network = nil
    }

    /// The transport through the network. It starts the device again after the system stopped its connection.
    func transport() async throws -> any BambuddyTransport {
        let (_, transport) = try ready()
        for _ in 0 ..< 60 {
            if try status().state == "Running" {
                return transport
            }
            try await Task.sleep(for: pause)
        }
        throw APIError.unreachable
    }

    private func ready() throws -> (TailnetProxy, any BambuddyTransport) {
        if let proxy, Self.answers(proxy.0.port) {
            return proxy
        }
        if proxy != nil {
            stop()
        }
        try start(network?.control)
        let opened = try library.proxy()
        let made = (opened, library.transport(through: opened))
        proxy = made
        return made
    }

    private func start(_ control: URL?) throws {
        guard !isStarted else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if canImport(Darwin)
            // The folder has the key of this device. A copy on a different device is not valid.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var folder = folder
            try folder.setResourceValues(values)
        #endif
        try library.start(folder: folder.path, control: control?.absoluteString)
        isStarted = true
    }

    private func stop() {
        if isStarted {
            library.stop()
        }
        isStarted = false
        proxy = nil
    }

    private func status() throws -> Status {
        guard isStarted else { throw APIError.unreachable }
        return try JSONDecoder().decode(Status.self, from: library.status())
    }

    /// iOS closes the local port of an app that sleeps.
    private static func answers(_ port: UInt16) -> Bool {
        #if canImport(Darwin)
            let handle = socket(AF_INET, SOCK_STREAM, 0)
        #elseif canImport(Android)
            let handle = socket(AF_INET, Int32(SOCK_STREAM), 0)
        #else
            let handle = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #endif
        guard handle >= 0 else { return false }
        defer { close(handle) }
        var address = sockaddr_in()
        #if canImport(Darwin)
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(handle, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }
}
