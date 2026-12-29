@testable import BambuddyAPI
@testable import BambuddyCore
import Foundation
@testable import ReflexKit
import Testing

/// A read that started before a change, or an answer that comes after the person went on.
/// These tests call only `update`, so they need no server.
@MainActor
@Suite("Old reads and late errors")
struct OldReadTests {
    /// The names of the requests that this event starts.
    private func runs<State, Action, Message>(
        _ model: ScreenModel<State, Action, Message>, _ state: inout State,
        _ event: ScreenModel<State, Action, Message>.Event,
    ) -> [String] {
        model.update(&state, event).operations.compactMap { operation in
            if case let .run(id, _) = operation { id } else { nil }
        }
    }

    // MARK: Projects

    private let projects = ProjectsModel(client: walkClient, clock: TestClock())

    private func project(_ id: Int) throws -> Project {
        try JSONDecoder().decode(Project.self, from: Data(#"{"id":\#(id),"name":"P","status":"active"}"#.utf8))
    }

    private func opened() throws -> ProjectsState {
        var state = ProjectsState()
        state.projects = try [project(1), project(2)]
        state.hasLoaded = true
        state.isVisible = true
        state.opened = 1
        state.project = state.projects[0]
        state.parts = [ProjectPart(id: 5, name: "Screw", needed: 9, acquired: 3)]
        state.rights.changes = true
        return state
    }

    @Test("After a new number of parts, the list is read again")
    func count() throws {
        var state = try opened()
        state.unsent[5] = 4
        let part = ProjectPart(id: 5, name: "Screw", needed: 9, acquired: 4)
        #expect(runs(projects, &state, .message(.counted(5, sent: 4, .success(part)))).contains("parts"))
        #expect(state.parts == [part])
    }

    @Test("A failed number is visible also after the person left the project")
    func lateCount() throws {
        var state = try opened()
        state.unsent[5] = 4
        #expect(runs(projects, &state, .action(.close)) == ["count-5"])
        _ = runs(projects, &state, .message(.counted(5, sent: 4, .failure(.forbidden))))
        _ = try runs(projects, &state, .message(.loaded(.success([project(1)]))))
        #expect(state.lateError?.kind == .forbidden)
        _ = runs(projects, &state, .action(.open(1)))
        #expect(state.lateError == nil)
    }

    @Test("The status of one project does not stop the status of a different one")
    func status() throws {
        var state = try opened()
        #expect(runs(projects, &state, .action(.setStatus(.completed))) == ["status-1"])
        state.opened = 2
        state.project = state.projects[1]
        #expect(runs(projects, &state, .action(.setStatus(.completed))) == ["status-2"])
        _ = runs(projects, &state, .message(.statusSet(1, .failure(.forbidden))))
        #expect(state.error == nil)
        #expect(state.lateError?.kind == .forbidden)
    }

    @Test("A part goes only to its own project")
    func part() throws {
        var state = try opened()
        state.opened = 2
        state.parts = []
        let part = ProjectPart(id: 6, name: "Nut", needed: 1, acquired: 0)
        _ = runs(projects, &state, .message(.savedPart(project: 1, .success(part))))
        #expect(state.parts == [])
    }

    // MARK: Filament

    @Test("After the archive of a spool, the list is read again")
    func archive() {
        let model = FilamentModel(client: walkClient)
        var state = FilamentState()
        state.spools = [Spool(id: 1, material: "PLA")]
        #expect(runs(model, &state, .message(.archived(1, .success(true)))) == ["load"])
        #expect(state.spools.isEmpty)
    }

    @Test("A read of the spools keeps the error of the form")
    func formError() {
        let model = FilamentModel(client: walkClient)
        var state = FilamentState()
        state.spools = [Spool(id: 1, material: "PLA")]
        _ = runs(model, &state, .action(.openSpool(1)))
        _ = runs(model, &state, .message(.saved(.failure(.forbidden))))
        _ = runs(model, &state, .message(.loaded(.success(state.spools))))
        #expect(state.error?.kind == .forbidden)
        _ = runs(model, &state, .action(.closeSpool))
        #expect(state.error == nil)
    }

    @Test("After a change of the shopping list, the list is read again")
    func shopping() {
        let model = StockModel(client: walkClient, clock: TestClock())
        var state = StockState()
        let item = ShoppingItem(id: 1, kind: FilamentKind(material: "PLA"))
        #expect(runs(model, &state, .message(.changed(.success(item)))) == ["load"])
        #expect(runs(model, &state, .message(.removed(1, .success(true)))) == ["load"])
        #expect(state.items.isEmpty)
    }

    // MARK: Printer

    @Test("A switch of the plug ends the read that started before it")
    func plug() {
        let status = PrinterStatus()
        let model = PrinterCareModel(printer: 1, status: status, client: walkClient, clock: TestClock())
        var state = PrinterCareState(status: status)
        state.plug = SmartPlug(id: 1, name: "Plug", isOn: true)
        state.isSwitching = true
        #expect(runs(model, &state, .message(.switched(false, .success(true)))) == ["plug"])
        #expect(state.plug?.isOn == false)
    }

    @Test("The end of a skip does not stop the read of a different panel", arguments: [true, false])
    func skip(isDryer: Bool) {
        var status = PrinterStatus()
        status.phase = .printing
        let snapshot = PrinterSnapshot(printer: Printer(id: 1, name: "X"), status: status)
        let model = PrinterDetailModel(snapshot: snapshot, client: walkClient, clock: TestClock(), onStatus: { _ in })
        var state = PrinterDetailState(snapshot: snapshot)
        state.panel = isDryer ? .dryer(0) : .objects
        state.command = .skip([1])
        #expect(runs(model, &state, .message(.accepted(.success(true)))) == (isDryer ? [] : ["panel"]))
    }

    @Test("A file leaves the tray with the answer of the server")
    func tray() {
        let model = VirtualPrinterModel(client: walkClient, clock: TestClock())
        var state = VirtualPrinterState()
        state.content = VirtualPrinterContent(
            printers: [VirtualPrinter(id: 1, name: "V", mode: .review)],
            uploads: [1, 2].map { PendingUpload(id: $0, filename: "\($0).3mf") },
        )
        _ = runs(model, &state, .action(.accept(1)))
        _ = runs(model, &state, .message(.finished(accepted: "1", nil)))
        #expect(state.content.uploads.map(\.id) == [2])
        _ = runs(model, &state, .action(.accept(2)))
        _ = runs(model, &state, .message(.finished(accepted: nil, .forbidden)))
        #expect(state.content.uploads.map(\.id) == [2])
    }

    // MARK: Queue

    private let queue = QueueModel(client: walkClient, clock: TestClock())

    private var waiting: QueueState {
        var state = QueueState()
        state.items = [1, 2].map { QueueItem(id: $0, name: "J", position: $0) }
        state.hasLoaded = true
        state.isVisible = true
        return state
    }

    @Test("A removed item leaves the queue with the answer of the server")
    func removal() {
        var state = waiting
        _ = runs(queue, &state, .action(.requestRemoval(2)))
        _ = runs(queue, &state, .action(.confirmRemoval))
        #expect(runs(queue, &state, .message(.finished(nil, removed: 2))) == ["load"])
        #expect(state.items.map(\.id) == [1])
    }

    @Test("A hidden queue does not read the server after a command")
    func hidden() {
        var state = waiting
        state.isVisible = false
        #expect(runs(queue, &state, .message(.finished(nil))).isEmpty)
        #expect(runs(queue, &state, .message(.taskFinished(.clearPlate(printer: 1), nil))).isEmpty)
    }

    @Test("The error of a command stays after a different command and a read")
    func commandError() {
        var state = waiting
        _ = runs(queue, &state, .message(.finished(.unreachable)))
        _ = runs(queue, &state, .message(.taskFinished(.clearPlate(printer: 1), nil)))
        _ = runs(queue, &state, .message(.loaded(.success(state.items))))
        #expect(state.error?.kind == .unreachable)
        _ = runs(queue, &state, .action(.dismissError))
        _ = runs(queue, &state, .message(.loaded(.failure(.unreachable))))
        #expect(state.error?.kind == .unreachable)
        _ = runs(queue, &state, .message(.loaded(.success(state.items))))
        #expect(state.error == nil)
    }

    // MARK: History

    @Test("A list from before the change keeps the new star", arguments: [true, false])
    func star(isAnswered: Bool) {
        let model = ArchiveModel(client: walkClient, clock: TestClock())
        let old = ArchivedPrint(id: 1, name: "Vase")
        var new = old
        new.isFavorite = true
        var state = ArchiveState()
        state.prints = [old]
        _ = runs(model, &state, .action(.refresh))
        _ = runs(model, &state, .action(.setFavorite(id: 1, true)))
        let answer = ArchiveMessage.favorite(id: 1, previous: false, .success(new))
        if isAnswered {
            _ = runs(model, &state, .message(answer))
        }
        _ = runs(model, &state, .message(.page(.success([old]), offset: 0)))
        #expect(state.prints[0].isFavorite)
        if !isAnswered {
            _ = runs(model, &state, .message(answer))
        }
        #expect(state.stars.isEmpty)
        // A later list has the last word.
        _ = runs(model, &state, .message(.page(.success([old]), offset: 0)))
        #expect(!state.prints[0].isFavorite)
    }

    // MARK: Upload

    @Test("A stop after the last byte looks for the file", arguments: [0.5, 1])
    func stop(progress: Double) {
        let model = UploadModel(client: walkClient, clock: TestClock())
        var state = UploadState()
        state.phase = .sending
        state.progress = progress
        #expect(runs(model, &state, .action(.stop)) == (progress < 1 ? [] : ["send"]))
        #expect(state.phase == (progress < 1 ? .ready : .checking))
        _ = runs(model, &state, .message(.stopped))
        #expect(state.phase == .ready)
        #expect(state.failure == nil)
    }
}
