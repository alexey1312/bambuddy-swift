#if canImport(CTailscale)
    import BambuddyAPI
    import BambuddyCore
    import CTailscale
    import Foundation
    import Network

    extension TailnetNode {
        static let shared = TailnetNode(
            library: AppleTailnet(),
            folder: URL.applicationSupportDirectory.appending(path: "Tailnet", directoryHint: .isDirectory),
        )
    }

    /// The library of Tailscale in the app. See docs/tailnet.md.
    final class AppleTailnet: TailnetLibrary, @unchecked Sendable {
        /// Only the actor `TailnetNode` uses the library, one call after the other.
        private var handle: tailscale?

        func start(folder: String, control: String?) throws {
            let made = tailscale_new()
            tailscale_set_logfd(made, -1)
            tailscale_set_dir(made, folder)
            tailscale_set_hostname(made, "layerbay")
            if let control {
                tailscale_set_control_url(made, control)
            }
            guard tailscale_start(made) == 0 else {
                tailscale_close(made)
                throw APIError.unreachable
            }
            handle = made
        }

        func stop() {
            if let handle {
                tailscale_close(handle)
            }
            handle = nil
        }

        func status() throws -> Data {
            var text: UnsafeMutablePointer<CChar>?
            guard let handle, tailscale_status_json(handle, &text) == 0, let text else { throw APIError.unreachable }
            defer { free(text) }
            return Data(bytes: text, count: strlen(text))
        }

        func proxy() throws -> TailnetProxy {
            var address = [CChar](repeating: 0, count: 64)
            var password = [CChar](repeating: 0, count: 33)
            var key = [CChar](repeating: 0, count: 33)
            guard let handle, tailscale_loopback(handle, &address, 64, &password, &key) == 0,
                  let port = Self.text(address).split(separator: ":").last.flatMap({ UInt16($0) })
            else { throw APIError.unreachable }
            return TailnetProxy(port: port, password: Self.text(password), key: Self.text(key))
        }

        func transport(through proxy: TailnetProxy) -> any BambuddyTransport {
            URLSessionTransport {
                guard let port = NWEndpoint.Port(rawValue: proxy.port) else { return }
                let configuration = ProxyConfiguration(socksv5Proxy: .hostPort(host: "127.0.0.1", port: port))
                configuration.applyCredential(username: "tsnet", password: proxy.password)
                $0.proxyConfigurations = [configuration]
            }
        }

        private static func text(_ characters: [CChar]) -> String {
            String(decoding: characters.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }
    }
#endif
