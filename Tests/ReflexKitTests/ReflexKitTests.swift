import Foundation
import ReflexKit
import ReflexServer
import Testing

private struct CounterState: Codable, Equatable {
    var value = 0
}

private enum CounterAction {
    case add, nothing, later, replace, cancel
}

@MainActor
private final class Counter: ScreenModel<CounterState, CounterAction, Int>, IntrospectionProviding {
    var updates = 0

    override func update(_ state: inout CounterState, _ event: Event) -> Effect<Int> {
        updates += 1
        switch event {
        case .action(.add): state.value += 1
        case .action(.nothing): break
        case .action(.later): return .run(id: "work") { send in
                try? await Task.sleep(for: .milliseconds(20))
                send(10)
            }
        case .action(.replace): return .run(id: "work") { $0(100) }
        case .action(.cancel): return .cancel("work")
        case let .message(value): state.value += value
        }
        return .none
    }

    var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "counter", state: state,
            actions: [IntrospectionAction("add") { self.send(.add) }],
            lentActions: [IntrospectionAction("nothing") { self.send(.nothing) }],
            child: IntrospectionNode(
                name: "leaf", state: ["ready": true],
                actions: [IntrospectionAction("set", "value", Int.self) { self.receive($0) }],
            ),
        )
    }
}

@MainActor
@Suite("Reflex")
struct ReflexKitTests {
    @Test("One action is one update and one publication")
    func onePublication() {
        let model = Counter(initialState: CounterState())
        var publications = 0
        model.onChange = { publications += 1 }
        model.send(.add)
        #expect(model.state.value == 1)
        #expect(model.updates == 1)
        #expect(publications == 1)
        model.send(.nothing)
        #expect(publications == 1)
    }

    @Test("A task that was replaced or cancelled delivers nothing")
    func replacedTask() async throws {
        let model = Counter(initialState: CounterState())
        model.send(.later)
        model.send(.replace)
        try await Task.sleep(for: .milliseconds(60))
        #expect(model.state.value == 100)
        model.send(.later)
        model.send(.cancel)
        try await Task.sleep(for: .milliseconds(60))
        #expect(model.state.value == 100)
        model.close()
        model.send(.add)
        #expect(model.state.value == 100)
    }

    @Test("The focused screen has its own actions and the lent actions")
    func focus() throws {
        let model = Counter(initialState: CounterState())
        let session = IntrospectionSession(model)
        #expect(session.screen().path == ["counter", "leaf"])
        #expect(session.screen().actions.map(\.name) == ["set", "nothing"])
        try session.perform("set", input: .object(["value": .number(5)]))
        #expect(model.state.value == 5)
        #expect(throws: IntrospectionError.unknownAction("add", available: ["set", "nothing"])) {
            try session.perform("add")
        }
        #expect(throws: IntrospectionError.self) { try session.perform("set", input: .object(["value": .string("x")])) }
    }

    @Test("A tool operates the screen through the Unix socket")
    func socket() async throws {
        let model = Counter(initialState: CounterState())
        let session = IntrospectionSession(model)
        let endpoint = IntrospectionEndpoint.unix(path: "/tmp/reflex-test-\(UUID().uuidString.prefix(8)).sock")
        let server = IntrospectionServer(endpoint: endpoint) { line in await session.respond(toLine: line) }
        try server.start()
        let line = Data(#"{"command":"do","action":"set","input":{"value":3}}"#.utf8)
        let answer = try await Task.detached { try IntrospectionClient.send(line, to: endpoint) }.value
        #expect(try JSONDecoder().decode(IntrospectionResponse.self, from: answer).ok)
        #expect(model.state.value == 3)
    }
}
