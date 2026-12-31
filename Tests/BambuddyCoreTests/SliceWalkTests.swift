@testable import BambuddyAPI
@testable import BambuddyCore
import Foundation
@testable import ReflexKit
import Testing

/// Visits each order of taps and answers on the card of a model from MakerWorld. It needs no server.
@MainActor
@Suite("Walk of the slicing")
struct SliceWalkTests {
    private typealias World = WalkWorld<ImportState>

    private let model = ImportModel(client: walkClient, clock: TestClock(), open: { _ in })

    @Test("The card offers only the file of its own model")
    func share() {
        walk(shares: true).check(from: start, rules: [
            ("Print sends the model on the screen", { !$0.notes.contains("prints a different model") }),
            ("the sliced file belongs to the file on the screen", { world in
                world.state.sliced.map { $0.id == (world.state.file?.id ?? 0) * 10 } ?? true
            }),
            ("without requests, nothing is busy", { !$0.isQuiet || !$0.state.isBusy }),
        ], goals: [
            ("model 1 is sliced", { $0.state.sliced?.id == 10 }),
            ("model 2 is saved", { $0.state.file?.id == 2 }),
        ])
    }

    @Test("A slow answer or a closed card does not permit a second slice job, and no job is lost")
    func oneJob() {
        walk(shares: false).check(from: start, rules: [
            ("nothing drops a slice job", { world in
                !world.notes.contains { $0.hasPrefix("unheard: start") }
            }),
            ("the app follows each job until its end", { !$0.isQuiet || $0.state.works.isEmpty }),
            ("the card of the file shows its job", { world in
                world.state.works.isEmpty || world.state.file == nil || world.state.isBusy || world.state.isSlicing
            }),
            ("no second job starts while the first one runs", { world in
                world.server["running"] != "1 1 " || world.notes.contains("ambiguous")
            }),
        ], goals: [
            ("model 1 is sliced", { $0.state.sliced?.id == 10 }),
            ("the result comes to a closed card", { $0.notes.contains("result without a card") }),
            ("the card opens again during the job", { $0.notes.contains("card is back") }),
        ])
    }

    /// The file of model 1 is in the library. A sliced file has the number of its model and a zero.
    private var start: World {
        var state = ImportState()
        state.isOpen = true
        state.link = ModelLink(model: 1)
        state.step = .saved
        state.card = card(1)
        state.file = file(1)
        state.hasSlicer = true
        return World(state: state, server: [:])
    }

    private func card(_ id: Int) -> ModelCard {
        ModelCard(link: ModelLink(model: id), plates: [], libraryFiles: [])
    }

    private func file(_ id: Int) -> LibraryFile {
        LibraryFile(id: id, name: "\(id).3mf")
    }

    private func job(_ id: Int, _ status: String) -> Result<SliceJob, APIError> {
        let result = #"{"library_file_id":\#(id * 10),"filename":"\#(id).gcode.3mf"}"#
        let text = #"{"job_id":\#(id),"status":"\#(status)","result":\#(result)}"#
        guard let job = try? JSONDecoder().decode(SliceJob.self, from: Data(text.utf8)) else {
            return .failure(.badAnswer)
        }
        return .success(job)
    }

    private func walk(shares: Bool) -> Walk<ImportState, ImportAction, ImportMessage> {
        Walk(
            model: model, events: { events($0.state, shares: shares) }, tag: tag,
            serve: { tag, server in
                if tag.hasPrefix("start") {
                    server["running", default: ""] += "\(number(tag)) "
                } else if tag.hasPrefix("follow") {
                    server["running"] = nil
                }
                return "ok"
            },
            answer: { tag, reply, _ in answer(tag, isLost: reply == nil).map { ($0, $1, nil) } },
            note: { label, before, after in
                if before.state.file == nil, after.state.works.count < before.state.works.count {
                    return "result without a card"
                }
                if label == "open file 1", after.state.isSlicing { return "card is back" }
                let isOwn = before.state.sliced?.id == (before.state.file?.id ?? 0) * 10
                return label == "tap Print" && !isOwn ? "prints a different model" : nil
            },
            calm: {
                $0.successes = 0
                $0.hasLoadedRecent = false
            },
        )
    }

    private func events(
        _ state: ImportState, shares: Bool,
    ) -> [(String, ScreenModel<ImportState, ImportAction, ImportMessage>.Event)] {
        let canSlice = state.file != nil && !state.isSlicing && state.sliced == nil && state.hasSlicer == true
        let all: [(Bool, String, ScreenModel<ImportState, ImportAction, ImportMessage>.Event)] = [
            (true, "close", .action(.close)),
            (
                shares && state.link?.model != 2, "share model 2",
                .message(.openText("https://makerworld.com/en/models/2")),
            ),
            (!shares && state.file == nil, "open file 1", .message(.openFile(file(1)))),
            (state.step == .card, "save", .action(.save)),
            // A tap can come before the button is off.
            (canSlice && state.slice == nil, "tap Slice", .action(.slice)),
            (state.slice?.canSlice == true, "+confirm the slice", .action(.confirmSlice)),
            (state.sliced != nil, "tap Print", .action(.addToQueue)),
        ]
        return all.filter(\.0).map { ($0.1, $0.2) }
    }

    private func tag(
        _ id: String, _ label: String, _: ImportState, _ state: ImportState,
    ) -> (String, isWrite: Bool)? {
        switch id {
        case "main" where label == "save": ("save \(state.card?.link.model ?? 0)", true)
        case "main": ("resolve \(state.link?.model ?? 0)", false)
        case _ where id.hasPrefix("job"):
            label.contains("confirm") ? ("start slicing \(number(id))", true) : ("follow \(number(id))", false)
        case "slicer", "presets", "plates", "colors": (id, false)
        default: nil
        }
    }

    private func answer(_ tag: String, isLost: Bool) -> [(String, ImportMessage)] {
        let id = number(tag)
        let kind = tag.split(separator: " ")[0]
        if isLost {
            return switch kind {
            case "resolve": [(tag, .card(.failure(.unreachable)))]
            case "save": [(tag, .saved(.failure(.unreachable)))]
            case "start": [(tag, .job(file: id, .failure(.unreachable), nil))]
            default: []
            }
        }
        return switch kind {
        case "resolve": [(tag, .card(.success(card(id))))]
        case "save": [(tag, .saved(.success(file(id))))]
        case "start": [(tag, .job(file: id, job(id, "running"), nil))]
        case "follow": [("model \(id) is sliced", .job(file: id, job(id, "completed"), nil))]
        case "slicer": [(tag, .slicer(true))]
        case "presets": [(tag, .presets(.success(presets), nil))]
        case "plates": [(tag, .slicePlates([]))]
        default: [(tag, .sliceColors(nil))]
        }
    }

    private var presets: SlicePresets {
        func preset(_ name: String) -> SlicePreset {
            SlicePreset(source: "s", id: name, name: name)
        }
        return SlicePresets(
            printer: [preset("A1 0.4 nozzle")], process: [preset("p")], filament: [preset("PLA")],
        )
    }
}
