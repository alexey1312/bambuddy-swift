@testable import BambuddyAPI
@testable import BambuddyCore
import Foundation
@testable import ReflexKit
import Testing

/// Visits each order of taps and answers on screens where an answer can come late. It needs no server.
@MainActor
@Suite("Walk of late answers")
struct LateAnswerWalkTests {
    @Test("An answer to a removal never touches a different file")
    func removal() {
        func ids(_ text: String) -> [Int] {
            text.split(separator: ",").compactMap { Int($0) }
        }
        func content(_ text: String) -> LibraryContent {
            LibraryContent(files: ids(text).map { StoredFile(id: $0, filename: "\($0).3mf") })
        }
        var state = LibraryState()
        state.content = content("1,2"); state.isVisible = true; state.hasLoaded = true
        let walk = Walk<LibraryState, LibraryAction, LibraryMessage>(
            model: LibraryModel(client: walkClient),
            events: { world in
                var events: [(String, ScreenModel<LibraryState, LibraryAction, LibraryMessage>.Event)] = [
                    ("open 1", .action(.openFile(1))), ("open 2", .action(.openFile(2))),
                    ("back", .action(.closeFile)), ("confirm removal", .action(.confirmRemoval)),
                    ("cancel removal", .action(.cancelRemoval)), ("changed", .message(.changed)),
                ]
                if !world.state.isRemoving { events.append(("ask removal", .action(.requestRemoval))) }
                // The menu of a card is there also next to the page of a different file.
                events.append(("ask removal of card 2", .action(.requestFileRemoval(2))))
                return events
            },
            tag: { id, _, before, _ in id == "remove" ? ("remove \(before.removing!)", true) : ("load", false) },
            serve: { tag, server in
                if tag != "load" {
                    server["files"] = ids(server["files"]!).filter { $0 != number(tag) }
                        .map(String.init).joined(separator: ",")
                }
                return server["files"]!
            },
            answer: { tag, reply, _ in
                if tag == "load" { return [(
                    "load",
                    .loaded(reply.map { .success(content($0)) } ?? .failure(.unreachable)),
                    nil
                )] }
                return [(tag, .removed(number(tag), reply == nil ? .unreachable : nil), nil)]
            },
            note: removalNote,
            calm: { $0.successes = 0 },
        )
        walk.check(from: WalkWorld(state: state, server: ["files": "1,2"]), rules: [
            ("a file that the server keeps stays in the list", { world in
                let shown = Set(world.state.content.files.map(\.id))
                return ids(world.server["files"]!).allSatisfy(shown.contains)
            }),
            ("the error of a removal is not on the page of a different file", {
                !$0.notes.contains("error on the wrong page")
            }),
            ("each removal has its question", { !$0.notes.contains("removal without a question") }),
            ("a removal is not dropped unheard", { !$0.notes.contains { $0.hasPrefix("unheard") } }),
        ], goals: [
            ("a file is removed", { $0.server["files"] == "2" }),
            ("a card removes its file next to the page of a different file", {
                $0.server["files"] == "1" && $0.state.opened == 1
            }),
            ("the list shows the error of a removal", { $0.notes.contains("error in the list") }),
        ])
    }

    private func removalNote(
        _ label: String, _ before: WalkWorld<LibraryState>, _ after: WalkWorld<LibraryState>,
    ) -> String? {
        if label == "confirm removal", after.state.isRemoving, !before.state.isRemoving,
           !before.state.asksRemoval { return "removal without a question" }
        let isNew = before.state.error == nil && after.state.error != nil
        if label == "back", isNew { return "error in the list" }
        guard label.hasPrefix("no answer: remove"), isNew, let opened = after.state.opened else { return nil }
        return opened == number(label) ? nil : "error on the wrong page"
    }

    @Test("A drying at a later time is busy until its own answer")
    func drying() {
        var status = PrinterStatus(); status.phase = .idle
        var unit = FilamentUnit(id: 0, slots: []); unit.dryer = Dryer(limit: 65)
        status.units = [unit]; status.canDry = true
        let snapshot = PrinterSnapshot(printer: Printer(id: 1, name: "P"), status: status)
        let model = PrinterDetailModel(snapshot: snapshot, client: walkClient, clock: TestClock(), onStatus: { _ in })
        let walk = Walk<PrinterDetailState, PrinterDetailAction, PrinterDetailMessage>(
            model: model,
            events: { world in
                var events: [(
                    String,
                    ScreenModel<PrinterDetailState, PrinterDetailAction, PrinterDetailMessage>.Event
                )] = [
                    ("open the dryer", .action(.openPanel(.dryer(0)))), ("close the panel", .action(.closePanel)),
                    ("start in 2 h", .action(.setDryingDelay(2))),
                ]
                // The other button starts the dryer now.
                if world.state.drying.delay > 0 {
                    events.append(("+plan the drying", .action(.startDrying)))
                }
                return events
            },
            tag: { id, _, _, _ in id == "plan" ? ("plan a drying", true) : id == "panel" ? ("read plan", false) : (
                "dry now",
                true
            ) },
            serve: { tag, server in
                if tag == "plan a drying" { server["planned", default: ""] += "x" }
                if tag == "dry now" { server["now", default: ""] += "x" }
                return server["planned"] ?? ""
            },
            answer: { tag, reply, _ in
                let planned = (0 ..< (reply ?? "").count).map {
                    PlannedDrying(id: $0 + 1, unit: 0, temperature: 45, hours: 8)
                }
                switch tag {
                case "read plan":
                    return reply == nil ? [("plan", .plan(.failure(.unreachable)), nil)]
                        : [("recommended values", .plan(.success(DryingPlan(temperature: 50))), "read dryings")]
                case "read dryings": return reply == nil ? [] : [(
                        "list of planned dryings",
                        .plannedList(planned),
                        nil
                    )]
                case "plan a drying":
                    return [(
                        "plan a drying",
                        .planned(reply == nil ? nil : planned, reply == nil ? .unreachable : nil),
                        nil
                    )]
                default: return [("dry now", .accepted(reply == nil ? .failure(.unreachable) : .success(true)), nil)]
                }
            },
            calm: { $0.successes = 0 }, tapLimit: 2,
        )
        walk.check(from: WalkWorld(state: PrinterDetailState(snapshot: snapshot), server: [:]), rules: [
            ("the button waits for the answer", { !$0.waits("plan") || $0.state.isPlanning }),
            ("a drying is not dropped unheard", { !$0.notes.contains { $0.hasPrefix("unheard: plan") } }),
            ("the button does not wait without a request", { !$0.state.isPlanning || $0.waits("plan") }),
        ], goals: [("two dryings are planned", { $0.server["planned"] == "xx" })])
    }
}
