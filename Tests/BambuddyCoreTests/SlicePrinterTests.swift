@testable import BambuddyAPI
@testable import BambuddyCore
import Foundation
@testable import ReflexKit
import Testing

/// With the settings of the file, the server ignores the selected profiles. They are correct only for the same printer.
@MainActor
@Suite("Printer of a slice")
struct SlicePrinterTests {
    private func model(
        file: String?, nozzle: Double? = 0.4, own: [String] = [], names: [String]? = nil, profile: [String] = [],
    ) -> ImportModel {
        let model = ImportModel(client: walkClient, clock: TestClock(), open: { _ in })
        var state = ImportState()
        state.step = .saved
        state.file = LibraryFile(id: 1, name: "a.3mf")
        state.printerModels = own
        state.slice = SliceForm()
        if !profile.isEmpty {
            let plate = ModelPlate(id: 1, filaments: [], printers: profile, count: 1, isDefault: true)
            state.card = ModelCard(link: ModelLink(model: 1), plates: [plate], libraryFiles: [])
            state.plate = 1
        }
        func preset(_ name: String) -> SlicePreset {
            SlicePreset(source: "standard", id: name, name: name)
        }
        let printers = names ?? [
            "Bambu Lab H3C 0.2 nozzle", "Bambu Lab H3C 0.4 nozzle", "Bambu Lab A1 mini 0.4 nozzle",
            "Bambu Lab A1 0.2 nozzle", "Bambu Lab A1 0.4 nozzle", "Bambu Lab X1 Carbon 0.4 nozzle",
        ]
        let presets = SlicePresets(
            printer: printers.map(preset), process: [preset("p")], filament: [preset("PLA")],
        )
        let details = StoredFile(id: 1, filename: "a.3mf", printerModel: file, nozzle: nozzle)
        _ = model.update(&state, .message(.presets(.success(presets), details)))
        start = state
        return model
    }

    private final class Box { var state = ImportState() }
    private let box = Box()
    private var start: ImportState {
        get { box.state }
        nonmutating set { box.state = newValue }
    }

    private func select(_ model: ImportModel, _ name: String) -> SliceForm? {
        _ = model.update(&start, .action(.selectPreset(.printer, name)))
        return start.slice
    }

    @Test("The settings of the file follow the selected printer")
    func follow() {
        let model = model(file: "A1")
        #expect(start.slice?.printer?.name == "Bambu Lab A1 0.4 nozzle")
        #expect(start.slice?.usesFileSettings == true)
        let other = select(model, "Bambu Lab H3C 0.2 nozzle")
        #expect(other?.usesFileSettings == false && other?.permitsFileSettings == false)
        // A tap that comes before the switch is off changes nothing.
        _ = model.update(&start, .action(.setFileSettings(true)))
        #expect(start.slice?.usesFileSettings == false)
        #expect(select(model, "Bambu Lab A1 mini 0.4 nozzle")?.usesFileSettings == false)
        #expect(select(model, "Bambu Lab A1 0.4 nozzle")?.usesFileSettings == true)
    }

    @Test("The nozzle of the file must also be the same")
    func nozzleOfTheFile() {
        let model = model(file: "A1", nozzle: 0.2)
        #expect(start.slice?.printer?.name == "Bambu Lab A1 0.4 nozzle")
        #expect(start.slice?.usesFileSettings == false && start.slice?.permitsFileSettings == false)
        #expect(select(model, "Bambu Lab A1 0.2 nozzle")?.usesFileSettings == true)
    }

    @Test("When the printer or the nozzle is not known, the person decides")
    func unknown() {
        for (file, nozzle, names) in [("A1", nil, nil), (nil, 0.4, nil), ("A1", 0.4, ["My fast profile"])]
            as [(String?, Double?, [String]?)]
        {
            let model = model(file: file, nozzle: nozzle, names: names)
            #expect(start.slice?.usesFileSettings == false && start.slice?.permitsFileSettings == true)
            _ = model.update(&start, .action(.setFileSettings(true)))
            #expect(start.slice?.usesFileSettings == true)
        }
    }

    @Test("Without a printer in Bambuddy, the first choice has the nozzle 0.4")
    func nozzle() {
        _ = model(file: nil)
        #expect(start.slice?.printer?.name == "Bambu Lab H3C 0.4 nozzle")
        _ = model(file: "X1C")
        #expect(start.slice?.printer?.name == "Bambu Lab X1 Carbon 0.4 nozzle")
        _ = model(file: nil, names: ["Bambu Lab H3C 0.2 nozzle"])
        #expect(start.slice?.printer?.name == "Bambu Lab H3C 0.2 nozzle")
    }

    @Test("The own printer comes before the printer of the file")
    func own() {
        _ = model(file: "A1", own: ["X1C"])
        #expect(start.slice?.printer?.name == "Bambu Lab X1 Carbon 0.4 nozzle")
        #expect(start.slice?.usesFileSettings == false)
        _ = model(file: "A1", own: ["X1C", "A1"])
        #expect(start.slice?.printer?.name == "Bambu Lab A1 0.4 nozzle")
        #expect(start.slice?.usesFileSettings == true)
    }

    @Test("A profile of MakerWorld has the settings of its first printer only")
    func profile() {
        let model = model(file: nil, own: ["X1C"], profile: ["A1", "X1 Carbon"])
        #expect(start.slice?.printer?.name == "Bambu Lab X1 Carbon 0.4 nozzle")
        #expect(start.slice?.usesFileSettings == false)
        #expect(select(model, "Bambu Lab A1 0.4 nozzle")?.usesFileSettings == true)
    }
}
