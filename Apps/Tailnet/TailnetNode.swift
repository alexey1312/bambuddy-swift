#if canImport(CTailscale)
    import BambuddyAPI
    import BambuddyCore
    import CTailscale
    import Foundation
    import Network

    /// The app as a device in the Tailscale network of the user. The library runs inside the app and needs no VPN.
    actor TailnetNode: TailnetAccess {
        static let shared = TailnetNode()

        private struct Status: Decodable {
            var state: String
            var page: String?

            enum CodingKeys: String, CodingKey {
                case state = "BackendState"
                case page = "AuthURL"
            }
        }

        private struct Proxy {
            var port: UInt16
            var password: String
            var key: String
            var transport: URLSessionTransport
        }

        private static let folder = URL.applicationSupportDirectory.appending(
            path: "Tailnet",
            directoryHint: .isDirectory,
        )
        private static let mark = folder.appending(path: "joined")

        private var handle: tailscale?
        private var proxy: Proxy?

        nonisolated var isJoined: Bool {
            FileManager.default.fileExists(atPath: Self.mark.path)
        }

        nonisolated func join() -> AsyncStream<TailnetStatus> {
            AsyncStream { continuation in
                let task = Task {
                    await signIn { continuation.yield($0) }
                    continuation.finish()
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        }

        private func signIn(_ send: @Sendable (TailnetStatus) -> Void) async {
            do {
                try start()
                // The page of the sign-in is valid for some minutes.
                for _ in 0 ..< 900 {
                    let status = try status()
                    if status.state == "Running" {
                        try Data().write(to: Self.mark)
                        return send(.on)
                    }
                    if let page = status.page.flatMap(URL.init(string:)), page.scheme == "https" {
                        send(.needsSignIn(page))
                    }
                    try await Task.sleep(for: .seconds(1))
                }
                send(.failed)
            } catch is CancellationError {
                // The user cancelled.
            } catch {
                send(.failed)
            }
        }

        func leave() async {
            if let proxy = try? ready(), let url = URL(string: "http://127.0.0.1:\(proxy.port)/localapi/v0/logout") {
                var request = URLRequest(url: url, timeoutInterval: 10)
                request.httpMethod = "POST"
                request.setValue("localapi", forHTTPHeaderField: "Sec-Tailscale")
                request.setValue(
                    "Basic " + Data(":\(proxy.key)".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization",
                )
                _ = try? await URLSession.shared.data(for: request)
            }
            stop()
            try? FileManager.default.removeItem(at: Self.folder)
        }

        /// The transport through the network. It starts the device again after the system stopped its connection.
        func transport() async throws -> URLSessionTransport {
            let proxy = try ready()
            for _ in 0 ..< 60 {
                if try status().state == "Running" {
                    return proxy.transport
                }
                try await Task.sleep(for: .milliseconds(250))
            }
            throw APIError.unreachable
        }

        private func ready() throws -> Proxy {
            if let proxy, Self.answers(proxy.port) {
                return proxy
            }
            if proxy != nil {
                stop()
            }
            try start()
            guard let handle else { throw APIError.unreachable }
            var address = [CChar](repeating: 0, count: 64)
            var password = [CChar](repeating: 0, count: 33)
            var key = [CChar](repeating: 0, count: 33)
            guard tailscale_loopback(handle, &address, 64, &password, &key) == 0,
                  let port = Self.text(address).split(separator: ":").last.flatMap({ UInt16($0) }),
                  let end = NWEndpoint.Port(rawValue: port)
            else { throw APIError.unreachable }
            let secret = Self.text(password)
            let made = Proxy(port: port, password: secret, key: Self.text(key), transport: URLSessionTransport {
                let proxy = ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: end))
                proxy.applyCredential(username: "tsnet", password: secret)
                $0.proxyConfigurations = [proxy]
            })
            proxy = made
            return made
        }

        private func start() throws {
            guard handle == nil else { return }
            var folder = Self.folder
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // The folder has the key of this device. A copy on a different device is not valid.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            let made = tailscale_new()
            tailscale_set_logfd(made, -1)
            tailscale_set_dir(made, folder.path)
            tailscale_set_hostname(made, "layerbay")
            guard tailscale_start(made) == 0 else {
                tailscale_close(made)
                throw APIError.unreachable
            }
            handle = made
        }

        private func stop() {
            if let handle {
                tailscale_close(handle)
            }
            handle = nil
            proxy = nil
        }

        private func status() throws -> Status {
            var text: UnsafeMutablePointer<CChar>?
            guard let handle, tailscale_status_json(handle, &text) == 0, let text else { throw APIError.unreachable }
            defer { free(text) }
            return try JSONDecoder().decode(Status.self, from: Data(bytes: text, count: strlen(text)))
        }

        private static func text(_ characters: [CChar]) -> String {
            String(decoding: characters.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }

        /// iOS closes the local port of an app that sleeps.
        private static func answers(_ port: UInt16) -> Bool {
            let socket = socket(AF_INET, SOCK_STREAM, 0)
            guard socket >= 0 else { return false }
            defer { close(socket) }
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = port.bigEndian
            address.sin_addr.s_addr = inet_addr("127.0.0.1")
            return withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(socket, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
                }
            }
        }
    }

    /// Sends the requests for an address of Tailscale through the device in the app. Other requests go directly.
    struct TailnetTransport: BambuddyTransport {
        let direct = URLSessionTransport()

        private func usesNode(_ url: URL) -> Bool {
            TailnetNode.shared.isJoined && ServerAddress.isTailnet(url.host() ?? "")
        }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            guard usesNode(request.url) else { return try await direct.send(request) }
            return try await TailnetNode.shared.transport().send(request)
        }

        func webSocket(_ url: URL) -> AsyncThrowingStream<String, any Error> {
            usesNode(url) ? through { $0.webSocket(url) } : direct.webSocket(url)
        }

        func imageStream(_ request: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
            usesNode(request.url) ? through { $0.imageStream(request) } : direct.imageStream(request)
        }

        private func through<Item: Sendable>(
            _ open: @escaping @Sendable (URLSessionTransport) -> AsyncThrowingStream<Item, any Error>?,
        ) -> AsyncThrowingStream<Item, any Error> {
            AsyncThrowingStream { continuation in
                let task = Task {
                    do {
                        if let items = try await open(TailnetNode.shared.transport()) {
                            for try await item in items {
                                continuation.yield(item)
                            }
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        }
    }
#endif
