@testable import BambuddyAPI
@testable import BambuddyCore
import Foundation
@testable import ReflexKit
import Testing

/// A request of a model, as the app and the server see it.
struct WalkRequest: Hashable {
    var id: String
    var tag: String
    var isWrite: Bool
    /// What the server answered. nil: the server did not see the request.
    var reply: String?
    /// false after the app stops the wait. The server does not know that.
    var isHeard = true
}

/// The real state of a model, and the server with the requests on their way.
struct WalkWorld<State: Equatable>: Hashable {
    var state: State
    var server: [String: String]
    var requests: [WalkRequest] = []
    var notes: Set<String> = []
    var taps = 0

    func hash(into hasher: inout Hasher) {
        hasher.combine(server)
        hasher.combine(requests)
        hasher.combine(notes)
        hasher.combine(taps)
    }

    func waits(_ id: String) -> Bool { requests.contains { $0.id == id && $0.isHeard } }
    var isQuiet: Bool { requests.isEmpty }
}

/// Describes one screen for the walker: what a person does, what the server does, and which answers come.
/// Each move calls the real `update` of the model.
@MainActor
struct Walk<State: Equatable & Sendable, Action: Sendable, Message: Sendable> {
    typealias World = WalkWorld<State>
    typealias Event = ScreenModel<State, Action, Message>.Event

    var model: ScreenModel<State, Action, Message>
    /// A label that starts with "+" costs one tap.
    var events: (World) -> [(String, Event)]
    var tag: (_ id: String, _ label: String, _ before: State, _ after: State) -> (String, isWrite: Bool)?
    var serve: (_ tag: String, _ server: inout [String: String]) -> String
    var answer: (_ tag: String, _ reply: String?, _ state: State) -> [(String, Message, next: String?)]
    var note: (_ label: String, _ before: World, _ after: World) -> String? = { _, _, _ in nil }
    var calm: (inout State) -> Void = { _ in }
    var tapLimit = 2

    func apply(_ label: String, _ event: Event, to world: World) -> World {
        var next = world
        for operation in model.update(&next.state, event).operations {
            switch operation {
            case let .run(id?, _):
                silence(id, by: label, &next)
                if let (tag, isWrite) = tag(id, label, world.state, next.state) {
                    next.requests.append(WalkRequest(id: id, tag: tag, isWrite: isWrite))
                }
            case .run: break
            case let .cancel(id): silence(id, by: label, &next)
            }
        }
        calm(&next.state)
        return next
    }

    private func silence(_ id: String, by label: String, _ world: inout World) {
        for index in world.requests.indices where world.requests[index].id == id && world.requests[index].isHeard {
            world.requests[index].isHeard = false
            if world.requests[index].isWrite {
                world.notes.insert("unheard: \(world.requests[index].tag) by \(label)")
            }
        }
        // Nobody sees the end of a read.
        world.requests.removeAll { !$0.isHeard && (!$0.isWrite || $0.reply != nil) }
    }

    func moves(_ world: World) -> [(label: String, node: World)] {
        (taps(world) + serverMoves(world) + answers(world)).map { label, node in
            var node = node
            if let note = note(label, world, node) {
                node.notes.insert(note)
            }
            return (label, node)
        }
    }

    private func taps(_ world: World) -> [(String, World)] {
        events(world).filter { !$0.0.hasPrefix("+") || world.taps < tapLimit }.map { label, event in
            var next = apply(label, event, to: world)
            next.taps += label.hasPrefix("+") ? 1 : 0
            return (label, next)
        }
    }

    private func serverMoves(_ world: World) -> [(String, World)] {
        var result: [(String, World)] = []
        for (index, request) in world.requests.enumerated() where request.reply == nil {
            // The server gets the requests of one kind in their order.
            guard !world.requests[..<index].contains(where: { $0.id == request.id && $0.reply == nil })
            else { continue }
            var next = world
            next.requests[index].reply = serve(request.tag, &next.server)
            if !request.isHeard {
                next.requests.remove(at: index)
                var lost = world
                lost.requests.remove(at: index)
                result.append(("lost on the way: \(request.tag)", lost))
            }
            result.append(("server: \(request.tag)", next))
        }
        return result
    }

    private func answers(_ world: World) -> [(String, World)] {
        var result: [(String, World)] = []
        for (index, request) in world.requests.enumerated() where request.isHeard {
            // The app can also lose the answer of a server that did the work.
            for reply in request.reply == nil ? [nil] : [nil, request.reply] {
                for (label, message, following) in answer(request.tag, reply, world.state) {
                    var next = world
                    if reply == nil, request.isWrite {
                        next.notes.insert(request.reply == nil ? "failed" : "ambiguous")
                    }
                    next.requests.remove(at: index)
                    if let following {
                        let request = WalkRequest(id: request.id, tag: following, isWrite: request.isWrite)
                        next.requests.insert(request, at: index)
                    }
                    let name = "\(reply == nil ? "no answer" : "answer"): \(label)"
                    result.append((name, apply(name, .message(message), to: next)))
                }
            }
        }
        return result
    }

    /// Fails when an order of events breaks a rule, when no order reaches a goal, or when the walk is not complete.
    func check(
        from start: World, rules: [(name: String, holds: (World) -> Bool)],
        goals: [(name: String, isReached: (World) -> Bool)], line: SourceLocation = #_sourceLocation,
    ) {
        let report = Walker<World>(moves: moves, rules: rules, goals: goals).walk(from: start)
        let trace = report.trace.joined(separator: " → ")
        #expect(trace.isEmpty, "\(report.rule ?? ""): \(trace)", sourceLocation: line)
        guard trace.isEmpty else { return }
        #expect(report.missedGoals.isEmpty, sourceLocation: line)
        #expect(report.isComplete, sourceLocation: line)
    }
}

/// The walks call only `update`, so nothing uses this client.
let walkClient = BambuddyClient(
    address: ServerAddress("bambuddy.local:8000")!, credential: Credential.none, transport: ForbiddenTransport(),
)

/// "remove 2" → 2
func number(_ tag: String) -> Int {
    tag.split(separator: " ").last.flatMap { Int($0) } ?? 0
}
