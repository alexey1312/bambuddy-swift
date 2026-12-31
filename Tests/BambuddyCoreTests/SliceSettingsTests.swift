import BambuddyAPI
@testable import BambuddyCore
@testable import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Settings before a slice")
    struct SliceSettingsTests {
        private func form(prepare: (DemoServer) async -> Void = { _ in }) async -> Driver {
            let app = await Driver(prepare: prepare)
            app.open("models")
            app.perform("selectModelsPage", .object(["page": .string("library")]))
            await app.until("the library is loaded") { app.state["hasLoaded"] == .bool(true) }
            app.perform("openFile", id: 204)
            app.perform("slice")
            await app.until("the slicer is there") { app.screen == "import" && app.state["hasSlicer"] == .bool(true) }
            app.perform("slice")
            await app.until("the form is complete") {
                app.importer?.slice?.canSlice == true && app.importer?.slice?.isReadingValues == false
            }
            app.perform("setFileSettings", .object(["isOn": .bool(false)]))
            return app
        }

        private func set(_ app: Driver, _ setting: SliceSetting, _ value: Double) {
            app.perform("setSetting", .object([
                "change": .object(["setting": .string(setting.rawValue), "value": .number(value)]),
            ]))
        }

        /// Slices, and gives the settings of the request.
        private func overrides(_ app: Driver) async -> [String: Any]? {
            app.perform("confirmSlice")
            await app.until("the server has the order") { await !app.requests("library/files/204/slice").isEmpty }
            return await app.requests("library/files/204/slice").last?.json?["process_overrides"] as? [String: Any]
        }

        @Test("Each setting starts with the value of the profile, and nothing goes to the server without a change")
        func start() async throws {
            let app = await form()
            let form = try #require(app.importer?.slice)
            #expect(form.shownSettings == SliceSettings(
                layerHeight: 0.2, walls: 2, infill: 15, supports: SliceSettings.Supports.none, onlyFromPlate: false,
                speed: 100,
            ))
            #expect(await overrides(app) == nil)
        }

        @Test("Only the changed value goes to the server")
        func walls() async throws {
            let app = await form()
            set(app, .walls, 4)
            let sent = try #require(await overrides(app))
            #expect(sent as? [String: String] == ["wall_loops": "4"])
        }

        @Test("The value of the profile, or a reset, is no change")
        func back() async {
            let app = await form()
            set(app, .walls, 4)
            set(app, .infill, 40)
            set(app, .walls, 2)
            app.perform("resetSetting", .object(["setting": .string("infill")]))
            #expect(app.importer?.slice?.settings == SliceSettings())
            #expect(await overrides(app) == nil)
        }

        @Test("The speed changes each kind of nozzle, and not the bridges or a percent value")
        func speed() async throws {
            let app = await form()
            set(app, .speed, 50)
            let sent = try #require(await overrides(app))
            #expect(sent["outer_wall_speed"] as? [String] == ["100", "80"])
            #expect(sent["support_speed"] as? [String] == ["100", "80"])
            #expect(sent["bridge_speed"] == nil)
            #expect(sent["support_interface_speed"] == nil)
            #expect(sent.count == 7)
        }

        @Test("Tree supports turn the supports on and select their type")
        func supports() async throws {
            let app = await form()
            app.perform("setOnlyFromPlate", .object(["isOn": .bool(true)]))
            #expect(app.importer?.slice?.settings == SliceSettings())
            app.perform("setSupports", .object(["supports": .string("tree")]))
            app.perform("setOnlyFromPlate", .object(["isOn": .bool(true)]))
            let sent = try #require(await overrides(app))
            #expect(sent as? [String: String] == [
                "enable_support": "1", "support_type": "tree(auto)", "support_on_build_plate_only": "1",
            ])
        }

        @Test("The supports of the file are visible, stay without a change, and a person can turn them off")
        func fileSupports() async throws {
            let app = await form { await $0.setFileSupports(true) }
            #expect(app.importer?.slice?.shownSettings.supports == .tree)
            #expect(app.importer?.slice?.settings == SliceSettings())
            app.perform("setSupports", .object(["supports": .string("none")]))
            #expect(try #require(await overrides(app)) as? [String: String] == ["enable_support": "0"])
        }

        @Test("A full infill gets a pattern that the slicer accepts")
        func full() async throws {
            let app = await form()
            set(app, .infill, 100)
            let sent = try #require(await overrides(app))
            #expect(sent as? [String: String] == [
                "sparse_infill_density": "100%", "sparse_infill_pattern": "zig-zag",
            ])
        }

        @Test("The layer height stays in the range of the nozzle")
        func height() async throws {
            let app = await form()
            set(app, .layerHeight, 0.5)
            #expect(app.importer?.slice?.shownSettings.layerHeight == 0.28)
            #expect(app.importer?.slice?.next(.layerHeight, 1) == nil)
            set(app, .layerHeight, 0.01)
            #expect(try #require(await overrides(app)) as? [String: String] == ["layer_height": "0.08"])
        }

        @Test("A different profile removes the changes and shows its own values")
        func profile() async {
            let app = await form()
            set(app, .walls, 5)
            let other = app.importer?.slice?.options(.process).last
            app.perform("selectPreset", .object([
                "preset": .object(["kind": .string("process"), "id": .string(other?.id ?? "")]),
            ]))
            #expect(app.importer?.slice?.settings == SliceSettings())
            await app.until("the new values are there") {
                app.importer?.slice?.shownSettings.layerHeight == 0.28
            }
        }

        @Test("Without the values, a change is possible, and the speed is not")
        func unknown() async throws {
            let app = await form { await $0.fail("slicer/preset-values", status: 404) }
            let form = try #require(app.importer?.slice)
            #expect(form.shownSettings.walls == nil && form.next(.walls, 1) == 2)
            #expect(!form.isAvailable(.speed))
            set(app, .speed, 50)
            set(app, .walls, 3)
            #expect(try #require(await overrides(app)) as? [String: String] == ["wall_loops": "3"])
        }

        @Test("With the settings of the file, the changes stay in the app and do not go to the server")
        func fileSettings() async {
            let app = await form()
            set(app, .walls, 4)
            app.perform("setFileSettings", .object(["isOn": .bool(true)]))
            set(app, .walls, 6)
            #expect(app.importer?.slice?.settings.walls == 4)
            #expect(await overrides(app) == nil)
        }

        @Test("The app says that the server used the settings of the file", arguments: [true, false])
        func ignored(asksForProfiles: Bool) async {
            let app = await form { await $0.setIgnoresProfiles(true) }
            app.perform("setFileSettings", .object(["isOn": .bool(!asksForProfiles)]))
            app.perform("confirmSlice")
            for _ in 0 ..< 10 where app.importer?.sliced == nil {
                await app.clock.advance(ImportModel.jobInterval)
            }
            #expect(app.importer?.sliced != nil)
            #expect(app.importer?.hasIgnoredProfiles == asksForProfiles)
        }

        @Test("The note about a slice also says that the server used the settings of the file")
        func ignoredAfterClose() async {
            let app = await form { await $0.setIgnoresProfiles(true) }
            app.perform("setFileSettings", .object(["isOn": .bool(false)]))
            app.perform("confirmSlice")
            app.app.main?.importer.send(.close)
            for _ in 0 ..< 10 where app.app.main?.state.slices.isEmpty == true {
                await app.clock.advance(ImportModel.jobInterval)
            }
            #expect(app.app.main?.state.slices.first?.hasIgnoredProfiles == true)
        }

        @Test("After a slice, the layers open above the card")
        func layers() async {
            let app = await form()
            app.perform("confirmSlice")
            for _ in 0 ..< 10 where app.importer?.sliced == nil {
                await app.clock.advance(ImportModel.jobInterval)
            }
            app.perform("openLayers")
            await app.until("the layers are ready") {
                app.screen == "layers" && app.state["phase"] == .string("ready")
            }
            #expect(app.state["file"]?["origin"] == .string("importer"))
            app.perform("close")
            #expect(app.screen == "import")
        }

        @Test("Only a project file has its own settings", arguments: [("a.STL", false), ("a.3mf", true)])
        func model(name: String, hasSettings: Bool) {
            let model = ImportModel(client: walkClient, clock: TestClock(), open: { _ in })
            var state = ImportState()
            _ = model.update(&state, .message(.openFile(LibraryFile(id: 1, name: name))))
            state.hasSlicer = true
            _ = model.update(&state, .action(.slice))
            // The switch is on only after the app knows that the file is for the selected printer.
            #expect(state.slice?.usesFileSettings == false)
            #expect(state.slice?.permitsFileSettings == hasSettings)
            _ = model.update(&state, .action(.setFileSettings(true)))
            #expect(state.slice?.usesFileSettings == hasSettings)
        }

        @Test("The nozzle comes from the name of the printer", arguments: [
            ("Bambu Lab A1 0.4 nozzle", 0.4), ("Bambu Lab X1 Carbon 0.2 nozzle", 0.2), ("Voron 2.4 0.6 nozzle", 0.6),
            ("My printer", 0.4),
        ])
        func nozzle(name: String, size: Double) {
            var form = SliceForm()
            form.printer = SlicePreset(source: "s", id: "1", name: name)
            #expect(form.nozzle == size)
        }
    }
}

private extension Driver {
    var importer: ImportState? {
        app.main?.importer.state
    }
}
