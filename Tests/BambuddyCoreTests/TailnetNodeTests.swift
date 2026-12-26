import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

/// A library that connects after a sign-in. Its proxy is a real local port, because the device checks the port.
private final class FakeLibrary: TailnetLibrary, @unchecked Sendable {
    private let lock = NSLock()
    private let server: DemoServer
    private var states: [String]
    private(set) var log: [String] = []
    private var listener: Int32 = -1
    var hasProxy = true

    init(_ states: [String], server: DemoServer = DemoServer()) {
        self.states = states
        self.server = server
    }

    private func note(_ text: String) {
        lock.withLock { log.append(text) }
    }

    func start(folder: String, control: String?) throws {
        note("start \(control ?? "tailscale")")
        try Data("key".utf8).write(to: URL(fileURLWithPath: folder).appendingPathComponent("key"))
    }

    func stop() {
        note("stop")
        close(listener)
    }

    func status() throws -> Data {
        lock.withLock { Data((states.count > 1 ? states.removeFirst() : states[0]).utf8) }
    }

    func proxy() throws -> TailnetProxy {
        guard hasProxy else { throw APIError.unreachable }
        #if canImport(Glibc)
            listener = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
            listener = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                _ = bind(listener, $0, size)
                _ = listen(listener, 8)
                _ = getsockname(listener, $0, &size)
            }
        }
        return TailnetProxy(port: UInt16(bigEndian: address.sin_port), password: "test", key: "test")
    }

    func transport(through _: TailnetProxy) -> any BambuddyTransport {
        note("transport")
        return server
    }

    /// The system closes the port of an app that sleeps.
    func sleep() {
        close(listener)
    }
}

@Suite("The device in the Tailscale network")
struct TailnetNodeTests {
    private static let running = #"{"BackendState":"Running"}"#
    private static let page = #"{"BackendState":"NeedsLogin","AuthURL":"https://login.tailscale.com/a/test"}"#
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    private func node(_ library: FakeLibrary) -> TailnetNode {
        TailnetNode(library: library, folder: folder, pause: .milliseconds(1))
    }

    private func join(_ node: TailnetNode, _ control: URL? = nil) async -> [TailnetStatus] {
        await node.join(host: "printers.home", control: control).reduce(into: []) { $0.append($1) }
    }

    @Test("The device remembers its network after a new start of the app")
    func remember() async throws {
        let first = FakeLibrary([Self.page, Self.running])
        let page = try #require(URL(string: "https://login.tailscale.com/a/test"))
        #expect(await join(node(first)) == [.needsSignIn(page), .on])
        let second = node(FakeLibrary([Self.running]))
        #expect(second.network == TailnetNetwork(hosts: ["printers.home"]))
    }

    @Test("Only the requests to the network use the device")
    func route() async throws {
        let library = FakeLibrary([Self.running])
        let node = node(library)
        _ = await join(node)
        let direct = DemoServer()
        await direct.setOffline(true)
        let transport = TailnetTransport(node, direct: direct)
        let inside = try #require(URL(string: "http://printers.home:8000/api/v1/auth/status"))
        let outside = try #require(URL(string: "http://192.168.1.20:8000/api/v1/auth/status"))
        #expect(try await transport.send(HTTPRequest(method: "GET", url: inside)).status == 200)
        await #expect(throws: (any Error).self) {
            try await transport.send(HTTPRequest(method: "GET", url: outside))
        }
    }

    @Test("A request starts the device again after the system closed its port")
    func sleep() async throws {
        let library = FakeLibrary([Self.running])
        let node = node(library)
        _ = await join(node)
        _ = try await node.transport()
        _ = try await node.transport()
        library.sleep()
        _ = try await node.transport()
        #expect(library.log == ["start tailscale", "transport", "stop", "start tailscale", "transport"])
    }

    @Test("The page of the sign-in must have encryption, but not on the server of the person")
    func pages() async throws {
        let open = #"{"BackendState":"NeedsLogin","AuthURL":"http://control.home/a/test"}"#
        #expect(await join(node(FakeLibrary([open, Self.running]))) == [.on])
        let control = try #require(URL(string: "http://control.home"))
        let page = try #require(URL(string: "http://control.home/a/test"))
        let library = FakeLibrary([open, Self.running])
        library.hasProxy = false
        #expect(await join(node(library), control) == [.needsSignIn(page), .on])
    }

    @Test("The end of the sign-in deletes the key, also when the library does not answer")
    func leave() async {
        let library = FakeLibrary([Self.running])
        library.hasProxy = false
        let node = node(library)
        _ = await join(node)
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("key").path))
        await node.leave()
        #expect(node.network == nil)
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }
}
