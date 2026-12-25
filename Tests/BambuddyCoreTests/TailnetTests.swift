import BambuddyAPI
@testable import BambuddyCore
import Foundation
import Testing

private final class FakeTailnet: TailnetAccess, @unchecked Sendable {
    let isJoined: Bool
    let (stream, input) = AsyncStream.makeStream(of: TailnetStatus.self)
    private(set) var hasLeft = false

    init(isJoined: Bool = false) {
        self.isJoined = isJoined
    }

    func join() -> AsyncStream<TailnetStatus> {
        stream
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
        model.send(.join)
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
        model.send(.join)
        model.send(.cancel)
        model.receive(.status(.on))
        #expect(model.state.status == .off)
        await until { access.hasLeft }
    }

    @Test("A saved sign-in is on from the start, and the user can leave")
    func leave() async {
        let access = FakeTailnet(isJoined: true)
        let model = TailnetModel(access: access) { _ in }
        #expect(model.state.status == .on)
        model.send(.leave)
        #expect(model.state.status == .off)
        await until { access.hasLeft }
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
