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

    @Test("A slow answer does not permit a second slice job")
    func oneJob() {
        walk(shares: false).check(from: start, rules: [
            ("only a close drops a slice job", { world in
                !world.notes.contains { $0.hasPrefix("unheard: start") && !$0.hasSuffix("close") }
            }),
            ("no second job starts while the first one is on its way", { world in
                world.server["jobs"] != "1 1 " || world.notes.contains("ambiguous")
                    || world.notes.contains { $0.hasSuffix("close") }
            }),
        ], goals: [("model 1 is sliced", { $0.state.sliced?.id == 10 })])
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
                    server["jobs", default: ""] += "\(number(tag)) "
                }
                return "ok"
            },
            answer: { tag, reply, _ in answer(tag, isLost: reply == nil).map { ($0, $1, nil) } },
            note: { label, before, _ in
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
        case "job" where label.contains("confirm"): ("start slicing \(state.file?.id ?? 0)", true)
        case "job": ("follow \(state.job?.id ?? 0)", false)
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
            case "start": [(tag, .job(.failure(.unreachable)))]
            default: []
            }
        }
        return switch kind {
        case "resolve": [(tag, .card(.success(card(id))))]
        case "save": [(tag, .saved(.success(file(id))))]
        case "start": [(tag, .job(job(id, "running")))]
        case "follow": [("model \(id) is sliced", .job(job(id, "completed")))]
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
