import BambuddyAPI
@testable import BambuddyCore
import Foundation
import Testing

private final class FakeTailnet: TailnetAccess, @unchecked Sendable {
    private(set) var network: TailnetNetwork?
    let (stream, input) = AsyncStream.makeStream(of: TailnetStatus.self)
    private(set) var hasLeft = false

    init(_ network: TailnetNetwork? = nil) {
        self.network = network
    }

    func join(host: String, control: URL?) -> AsyncStream<TailnetStatus> {
        network = TailnetNetwork(control: control, hosts: [host])
        return stream
    }

    func leave() async {
        hasLeft = true
    }
}

@MainActor
@Suite("Tailscale inside the app")
struct TailnetTests {
    private func until(_ condition: () -> Bool) async {
        for _ in 0 ..< 500 where !condition() {
            try? await Task.sleep(for: .milliseconds(2))
        }
        #expect(condition())
    }

    @Test("The sign-in opens the page one time, and then the app connects")
    func signIn() async throws {
        let access = FakeTailnet()
        var pages: [URL] = []
        var joins = 0
        let model = TailnetModel(access: access) { pages.append($0) }
        model.onJoin = { joins += 1 }
        let page = try #require(URL(string: "https://login.tailscale.com/a/test"))
        model.send(.join(host: "nas.example.ts.net"))
        #expect(model.state.status == .starting)
        access.input.yield(.needsSignIn(page))
        access.input.yield(.needsSignIn(page))
        await until { pages == [page] }
        access.input.yield(.on)
        access.input.finish()
        await until { joins == 1 }
        #expect(model.state.status == .on)
        #expect(pages == [page])
    }

    @Test("A cancelled sign-in removes the device, and a late answer changes nothing")
    func cancel() async {
        let access = FakeTailnet()
        let model = TailnetModel(access: access) { _ in }
        model.send(.join(host: "nas.example.ts.net"))
        model.send(.cancel)
        model.receive(.status(.on))
        #expect(model.state.status == .off)
        await until { access.hasLeft }
    }

    @Test("A saved sign-in is on from the start, and the user can leave")
    func leave() async {
        let access = FakeTailnet(TailnetNetwork())
        let model = TailnetModel(access: access) { _ in }
        #expect(model.state.status == .on)
        model.send(.leave)
        #expect(model.state.status == .off)
        await until { access.hasLeft }
    }

    @Test("An own control server, and a server name from this network")
    func ownControl() async {
        let access = FakeTailnet()
        let model = TailnetModel(access: access) { _ in }
        model.send(.setOwnControl(true))
        model.send(.setControl("no address"))
        model.send(.join(host: "NAS.home.example"))
        #expect(model.state.isControlWrong)
        #expect(model.state.status == .off)
        model.send(.setControl("https://headscale.example.com/"))
        model.send(.join(host: "NAS.home.example"))
        access.input.yield(.on)
        await until { model.state.status == .on }
        #expect(model.state.network?.control == URL(string: "https://headscale.example.com"))
        #expect(model.state.covers("nas.home.example"))
        #expect(!model.state.covers("other.home.example"))
    }

    @Test("A network without this server offers the connection again")
    func secondServer() {
        let model = TailnetModel(access: FakeTailnet(TailnetNetwork())) { _ in }
        model.send(.join(host: "nas.example.ts.net"))
        #expect(model.state.status == .on)
        model.send(.join(host: "nas.home.example"))
        #expect(model.state.status == .starting)
    }

    @Test("The short name of a server", arguments: [
        ("https://home-nas.example.ts.net:8449", "home-nas"), ("192.168.1.20:8000", "192.168.1.20:8000"),
        ("https://prints.example.com", "prints.example.com"),
    ])
    func shortName(text: String, name: String) {
        #expect(ServerAddress(text)?.shortName == name)
    }

    @Test("Only the addresses of Tailscale use the connection", arguments: [
        ("https://nas.example.ts.net:8449", true), ("100.64.0.1:8000", true), ("100.127.1.2", true),
        ("[fd7a:115c:a1e0::1]:8000", true), ("192.168.1.20:8000", false), ("100.128.0.1", false),
        ("https://ts.net.example.com", false), ("bambuddy.local", false),
    ])
    func addresses(text: String, isTailnet: Bool) {
        #expect(ServerAddress(text)?.isTailnet == isTailnet)
    }
}
