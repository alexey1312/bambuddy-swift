@testable import BambuddyAPI
@testable import BambuddyCore
import Foundation
@testable import ReflexKit
import Testing

/// The real state of the screen, and the prints as the server sees them.
private struct World: Hashable {
    struct Request: Hashable {
        var job: String
        var isAccepted = false
        /// false after the app stops the wait. The server does not know that.
        var isHeard = true
    }

    var state = PrintStartState()
    var requests: [Request] = []
    var waits: Set<String> = []
    /// An answer came for an accepted print, and the person did not learn about the print.
    var isSilent = false

    func hash(into hasher: inout Hasher) {
        hasher.combine(state.job?.name)
        hasher.combine(state.isSending)
        hasher.combine(requests)
        hasher.combine(waits)
    }
}

/// Visits each order of events of the start screen. It calls the real `update` and needs no server.
@MainActor
@Suite("Walk of the print start")
struct PrintStartWalkTests {
    private static let jobs = ["A", "B"].enumerated().map {
        PrintJob(origin: .library, source: .file($0.offset), name: $0.element)
    }

    private static let printer = PrinterSnapshot(printer: Printer(id: 1, name: "P"), status: PrinterStatus())

    private let model = PrintStartModel(
        client: BambuddyClient(
            address: ServerAddress("bambuddy.local:8000")!, credential: Credential.none,
            transport: ForbiddenTransport(),
        ), clock: TestClock(),
    )

    @Test("No order of events loses an accepted print")
    func noLostPrint() {
        var start = World()
        start.state.printers = [Self.printer]
        let report = Walker<World>(
            moves: moves,
            rules: [
                ("the person learns about each accepted print", { world in
                    !world.isSilent && !world.requests.contains { $0.isAccepted && !$0.isHeard }
                }),
                ("one print at a time", { $0.requests.count(where: \.isHeard) <= 1 }),
            ],
            goals: [
                ("a print is on its way", { $0.state.isSending }),
                ("the warning is visible", { $0.state.canBeInQueue }),
            ],
        ).walk(from: start)
        let trace = report.trace.joined(separator: " → ")
        #expect(trace.isEmpty, "\(report.rule ?? "")")
        #expect(report.missedGoals.isEmpty)
        #expect(report.isComplete)
    }

    private func apply(_ event: PrintStartModel.Event, to world: inout World) {
        for operation in model.update(&world.state, event).operations {
            switch operation {
            case .run(id: "send", _): world.requests.append(.init(job: world.state.job?.name ?? "?"))
            case let .run(id?, _): world.waits.insert(id)
            case .run: break
            case .cancel(id: "send"):
                for index in world.requests.indices {
                    world.requests[index].isHeard = false
                }
            case let .cancel(id): world.waits.remove(id)
            }
        }
    }

    private func moves(_ world: World) -> [(label: String, node: World)] {
        var events: [(String, PrintStartModel.Event)] = Self.jobs.map { ("open \($0.name)", .message(.open($0))) }
        events += [
            ("printers appear", .message(.printers([Self.printer]))), ("printers go", .message(.printers([]))),
            ("confirm", .action(.confirm)), ("cancel", .action(.cancel)), ("reload", .action(.reload)),
            ("dismiss the error", .action(.dismissError)),
        ]
        let screen = events.map { label, event in
            var next = world
            apply(event, to: &next)
            return (label, next)
        }
        return screen + server(world) + answers(world)
    }

    private func server(_ world: World) -> [(label: String, node: World)] {
        world.requests.indices.filter { !world.requests[$0].isAccepted }.map { index in
            var next = world
            next.requests[index].isAccepted = true
            return ("server accepts \(world.requests[index].job)", next)
        }
    }

    private func answers(_ world: World) -> [(label: String, node: World)] {
        var events: [(wait: String, label: String, message: PrintStartMessage)] = [
            ("plates", "plates arrive", .plates(.success([PrintPlate(id: 1)]))),
            ("plates", "plates fail", .plates(.failure(.unreachable))),
            ("defaults", "defaults arrive", .defaults(PrintOptions())),
        ]
        events.removeAll { !world.waits.contains($0.wait) }
        var result = events.map { event in
            var next = world
            next.waits.remove(event.wait)
            apply(.message(event.message), to: &next)
            return (label: event.label, node: next)
        }
        for (index, request) in world.requests.enumerated() where request.isHeard {
            let final: (String, APIError?) = request.isAccepted
                ? ("success", nil) : ("rejected", .rejected(status: 400, message: nil))
            for (label, error) in [final, ("no answer", .unreachable)] {
                var next = world
                next.requests.remove(at: index)
                apply(.message(.sent(printer: "P", error)), to: &next)
                let isTold = next.state.canBeInQueue || (error == nil && next.state.job == nil)
                next.isSilent = world.isSilent || (request.isAccepted && !isTold)
                result.append((label, next))
            }
        }
        return result
    }
}
