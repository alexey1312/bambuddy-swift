import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Library")
    struct LibraryTests {
        private func open() async -> Driver {
            let app = await Driver()
            app.open("models")
            await app.until("the library is loaded") { app.state["hasLoaded"] == .bool(true) }
            return app
        }

        private func library(_ app: Driver) -> LibraryState {
            app.app.main?.library.state ?? LibraryState()
        }

        @Test("Folders, their files and the way back")
        func folders() async {
            let app = await open()
            #expect(library(app).folders.map(\.name) == ["Home", "MakerWorld", "Virtual Printer"])
            #expect(library(app).files.map(\.title) == ["Spiral vase", "Drive gear", "Phone stand"])
            app.perform("openFolder", id: 2)
            #expect(library(app).folders.map(\.name) == ["Kitchen"])
            app.perform("openFolder", id: 3)
            #expect(library(app).files.count == 1)
            app.perform("closeFolder")
            #expect(library(app).folder == 2)
            app.perform("closeFolder")
            #expect(library(app).folder == nil)
        }

        @Test("A folder shows pictures of its own files and of the folders in it")
        func preview() async throws {
            let app = await open()
            let home = try #require(library(app).folders.first)
            #expect(library(app).preview(of: home).map(\.id) == [204, 205, 206])
        }

        @Test("The search finds files of all folders")
        func search() async {
            let app = await open()
            app.perform("search", text: "LAMP")
            #expect(library(app).files.map(\.id) == [205])
            #expect(library(app).folders.isEmpty)
            app.perform("search", text: "")
            #expect(library(app).folders.count == 3)
        }

        @Test("A sliced file goes to the printer of its model")
        func queue() async throws {
            let app = await open()
            app.perform("openFile", id: 203)
            app.perform("requestQueue")
            await app.until("the start screen is ready") {
                app.screen == "printStart" && app.state["isLoading"] == .bool(false)
            }
            #expect(app.state["printer"] == .number(2))
            app.perform("selectPrinter", id: 1)
            app.perform("confirm")
            await app.until("the file is in the queue") { app.state["sentTo"] == .string("Workshop") }
            let body = try #require(await app.requests("queue/").last?.body)
            let sent = try JSONDecoder().decode(JSONValue.self, from: body)
            #expect(sent["library_file_id"] == .number(203))
            #expect(sent["printer_id"] == .number(1))
        }

        @Test("A file that is not sliced goes to the slicer and not to the queue")
        func slice() async {
            let app = await open()
            app.perform("openFile", id: 202)
            app.perform("requestQueue")
            #expect(app.screen != "printStart")
            app.perform("slice")
            await app.until("the slicer is ready") { app.screen == "import" && app.state["hasSlicer"] == .bool(true) }
            #expect(app.state["step"] == .string("saved"))
            app.perform("slice")
            await app.until("the presets are there") { app.app.main?.importer.state.slice?.canSlice == true }
            app.perform("confirmSlice")
            await app.clock.advance(8)
            await app.until("the file is sliced") { app.state["sliced"] != nil }
            app.perform("close")
            await app.until("the library has the sliced file") {
                library(app).content.files.contains { $0.filename == "Drive gear.gcode.3mf" }
            }
        }

        @Test("Each color of the plate has its own profile")
        func sliceColors() async throws {
            let app = await open()
            app.perform("openFile", id: 204)
            app.perform("slice")
            await app.until("the slicer is ready") { app.screen == "import" && app.state["hasSlicer"] == .bool(true) }
            app.perform("slice")
            func form() -> SliceForm {
                app.app.main?.importer.state.slice ?? SliceForm()
            }
            await app.until("the colors are there") { form().canSlice }
            #expect(form().usedColors.map(\.id) == [1, 3])
            #expect(form().filaments[1]?.name.contains("PLA") == true)
            #expect(form().filaments[3]?.name.contains("PETG") == true)
            // This printer has no profile for PETG, so the person must select one.
            func select(_ printer: String) {
                app.perform("selectPreset", .object(["preset": .object([
                    "kind": .string("printer"), "id": .string(printer),
                ])]))
            }
            select("Bambu Lab P1S 0.4 nozzle")
            #expect(form().filaments[1] != nil && form().filaments[3] == nil && !form().canSlice)
            #expect(!form().usesFileSettings)
            select("Bambu Lab A1 0.4 nozzle")
            #expect(form().usesFileSettings)
            app.perform("selectSlicePlate", id: 2)
            await app.until("the second plate has its color") { form().usedColors.map(\.id) == [3] && form().canSlice }
            app.perform("confirmSlice")
            await app.until("the job runs") { app.state["job"] != nil }
            let body = try #require(await app.requests("library/files/204/slice").first?.body)
            let sent = try JSONDecoder().decode(JSONValue.self, from: body)
            #expect(sent["plate"] == .number(2))
            #expect(sent["use_embedded_settings"] == .bool(true))
            #expect(sent["filament_presets"]?.arrayValue?.count == 3)
        }

        @Test("The trash needs a confirmation, and an external file has no trash")
        func remove() async {
            let app = await open()
            app.perform("openFile", id: 208)
            app.perform("requestRemoval")
            #expect(app.state["asksRemoval"] == .bool(false))
            app.perform("openFile", id: 201)
            app.perform("requestRemoval")
            app.perform("cancelRemoval")
            app.perform("confirmRemoval")
            #expect(await app.requests("library/files/201").isEmpty)
            await app.server.fail("library/files/201", status: 403)
            app.perform("requestRemoval")
            app.perform("confirmRemoval")
            await app.until("the refusal is visible") { app.state["error"]?["kind"] == .string("forbidden") }
            #expect(app.state["opened"] == .number(201))
            await app.server.heal()
            app.perform("requestRemoval")
            app.perform("confirmRemoval")
            await app.until("the file is gone") { !library(app).content.files.contains { $0.id == 201 } }
            #expect(library(app).opened == nil)
        }

        @Test("The menu of a card works without the page of the file")
        func cardMenu() async {
            let app = await open()
            app.perform("requestFileQueue", id: 202)
            #expect(app.screen != "printStart")
            app.perform("requestFileRemoval", id: 208)
            #expect(app.state["asksRemoval"] == .bool(false))
            app.perform("requestFileRemoval", id: 201)
            #expect(library(app).opened == nil && library(app).removing == 201)
            app.perform("confirmRemoval")
            await app.until("the file is gone") { library(app).file(201) == nil }
            app.perform("requestFileQueue", id: 203)
            await app.until("the start screen is ready") {
                app.screen == "printStart" && app.state["isLoading"] == .bool(false)
            }
            app.perform("confirm")
            await app.until("the list says it") { library(app).sentTo != nil }
            #expect(library(app).sentFile == 203 && library(app).opened == nil)
            app.perform("dismissSent")
            #expect(library(app).sentTo == nil)
            app.perform("sliceFile", id: 202)
            await app.until("the slicer is open") { app.screen == "import" }
            #expect(app.app.main?.importer.state.file?.id == 202)
        }

        @Test("A new name keeps the ending of the file")
        func rename() async throws {
            let app = await open()
            func rename(_ name: String) {
                app.perform("requestRename", id: 203)
                app.perform("setName", text: name)
                app.perform("confirmRename")
            }
            app.perform("requestRename", id: 208)
            #expect(library(app).rename == nil)
            let title = try #require(library(app).file(203)?.title)
            for name in ["", "  ", "a/b", title, String(repeating: "x", count: 250)] {
                rename(name)
                #expect(library(app).newFilename == nil && library(app).renaming == nil)
            }
            #expect(await app.requests("library/files/203").isEmpty)
            rename(" Green stand ")
            await app.until("the name is new") { library(app).file(203)?.title == "Green stand" }
            let body = try #require(await app.requests("library/files/203").first?.body)
            let sent = try JSONDecoder().decode(JSONValue.self, from: body)
            #expect(sent["filename"] == .string("Green stand.gcode.3mf"))
            #expect(library(app).file(203)?.isSliced == true)
        }

        @Test("The refusal of a new name is visible, and the old name stays")
        func renameRefused() async {
            let app = await open()
            await app.server.fail("library/files/203", status: 403)
            app.perform("openFile", id: 201)
            app.perform("requestRename", id: 203)
            app.perform("setName", text: "New")
            app.perform("confirmRename")
            await app.until("the refusal is visible") { library(app).listError?.kind == .forbidden }
            #expect(library(app).error == nil && library(app).renaming == nil)
            #expect(library(app).file(203)?.title == "Phone stand")
        }

        @Test("A change on the server is visible without a refresh")
        func live() async {
            let app = await Driver()
            await app.until("the socket is open") { app.state["isLive"] == .bool(true) }
            app.open("models")
            await app.until("the library is loaded") { app.state["hasLoaded"] == .bool(true) }
            let count = await app.requests("library/files").count
            await app.server.broadcast(#"{"type":"library_files_changed","data":{}}"#)
            await app.until("the app reads") { await app.requests("library/files").count == count + 1 }
        }
    }

    @MainActor
    @Suite("Virtual printer")
    struct VirtualPrinterTests {
        private func state(_ app: Driver) -> VirtualPrinterState {
            app.app.main?.virtualPrinters.state ?? VirtualPrinterState()
        }

        private func open(mode: String = "review") async -> Driver {
            let app = await Driver(signedIn: false)
            await app.server.setVirtualPrinter(mode: mode)
            app.perform("setAddress", text: "bambuddy.local:8000")
            app.perform("connect")
            await app.until("the tray is loaded") { !state(app).content.printers.isEmpty }
            return app
        }

        private func items(_ app: Driver) -> [TrayItem] {
            state(app).content.printers.first.map { state(app).items(of: $0) } ?? []
        }

        @Test("The tray shows the files that wait, and the section has their number")
        func review() async {
            let app = await open()
            #expect(items(app).map(\.name) == ["Ribbed planter", "Drive gear"])
            #expect(app.app.main?.state.waitingFiles == 2)
            await app.clock.advance(16)
            await app.until("the new file is in the tray") { items(app).count == 3 }
        }

        @Test("An accepted file goes to the library")
        func accept() async {
            let app = await open()
            app.perform("openVirtualPrinter", id: 1)
            app.perform("accept", id: 41)
            await app.until("the file is accepted") { app.state["accepted"] == .string("Ribbed planter") }
            await app.until("the tray has one file") { items(app).map(\.uploadID) == [42] }
            app.perform("close")
            app.open("models")
            await app.until("the library has the file") {
                app.app.main?.library.state.content.files.contains { $0.title == "Ribbed planter" } == true
            }
        }

        @Test("Discard needs a confirmation, and a refusal keeps the file")
        func discard() async {
            let app = await open()
            app.perform("openVirtualPrinter", id: 1)
            app.perform("requestDiscard", id: 42)
            app.perform("cancelDiscard")
            app.perform("confirmDiscard")
            #expect(await app.requests("pending-uploads/42").isEmpty)
            await app.server.fail("pending-uploads/42", status: 400, body: #"{"detail":"Upload already processed"}"#)
            app.perform("requestDiscard", id: 42)
            app.perform("confirmDiscard")
            await app.until("the reason is visible") {
                app.state["error"]?["reason"] == .string("Upload already processed")
            }
            #expect(items(app).count == 2)
            await app.server.heal()
            app.perform("requestDiscard", id: 42)
            app.perform("confirmDiscard")
            await app.until("the file is gone") { items(app).map(\.uploadID) == [41] }
        }

        @Test("In the queue mode the tray shows the queue and opens it")
        func queue() async {
            let app = await open(mode: "queue")
            #expect(items(app).first?.name == "Phone stand")
            #expect(await app.requests("pending-uploads/").isEmpty)
            #expect(app.app.main?.state.waitingFiles == 0)
            app.perform("openVirtualPrinter", id: 1)
            await app.until("the queue is open") { app.screen == "queue" }
        }

        @Test("In the library mode the tray opens its folder")
        func library() async {
            let app = await open(mode: "library")
            #expect(items(app).count == 1)
            app.perform("openVirtualPrinter", id: 1)
            await app.until("the folder is open") {
                app.screen == "library" && app.app.main?.library.state.openedFolder?.name == "Virtual Printer"
            }
        }

        @Test("A server that refuses the list shows only the real printers", arguments: [403, 404])
        func refused(status: Int) async {
            let app = await Driver(signedIn: false)
            await app.server.fail("virtual-printers", status: status)
            app.perform("setAddress", text: "bambuddy.local:8000")
            app.perform("connect")
            await app.until("the printers are loaded") { app.app.main?.printers.state.hasLoaded == true }
            await app.until("the app asked") { await !app.requests("virtual-printers").isEmpty }
            await app.clock.advance(40)
            #expect(await app.requests("virtual-printers").count == 1)
            #expect(state(app).content.printers.isEmpty)
            #expect(state(app).error == nil)
        }

        @Test("A different section stops the requests")
        func hidden() async {
            let app = await open()
            app.open("filament")
            let count = await app.requests("virtual-printers").count
            await app.clock.advance(60)
            #expect(await app.requests("virtual-printers").count == count)
        }
    }

    @MainActor
    @Suite("Language")
    struct LanguageTests {
        @Test("The language changes immediately and stays after a sign-out")
        func language() async {
            let app = await Driver()
            #expect(app.app.state.language == .system)
            app.perform("openSettings")
            app.perform("selectLanguage", .object(["language": .string("kk")]))
            await app.until("the app has the language") { app.app.state.language == .kazakh }
            #expect(app.state["language"] == .string("kk"))
            app.perform("signOut")
            app.perform("confirmSignOut")
            await app.until("the session ended") { app.screen == "connection" }
            let next = await Driver(preferences: app.preferences)
            #expect(next.app.state.language == .kazakh)
            next.perform("openSettings")
            #expect(next.state["language"] == .string("kk"))
        }
    }
}
