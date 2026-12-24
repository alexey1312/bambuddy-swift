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
            #expect(app.state["order"]?["printerID"] == .number(2))
            app.perform("cancelQueue")
            app.perform("confirmQueue")
            #expect(await app.requests("library/files/add-to-queue").isEmpty)
            app.perform("requestQueue")
            app.perform("selectPrinter", id: 1)
            app.perform("confirmQueue")
            await app.until("the file is in the queue") { app.state["sentTo"] == .string("Workshop") }
            let body = try #require(await app.requests("library/files/add-to-queue").first?.body)
            let sent = try JSONDecoder().decode(JSONValue.self, from: body)
            #expect(sent["file_ids"] == .array([.number(203)]))
            #expect(sent["printer_id"] == .number(1))
        }

        @Test("The reason of a refused file is visible")
        func refused() async {
            let app = await open()
            await app.server.fail(
                "library/files/add-to-queue", status: 400, body: #"{"detail":"Printer not found"}"#,
            )
            app.perform("openFile", id: 201)
            app.perform("requestQueue")
            app.perform("confirmQueue")
            await app.until("the reason is visible") {
                app.state["error"]?["reason"] == .string("Printer not found")
            }
            #expect(app.state["sentTo"] == nil)
        }

        @Test("A file that is not sliced goes to the slicer and not to the queue")
        func slice() async {
            let app = await open()
            app.perform("openFile", id: 202)
            app.perform("requestQueue")
            #expect(app.state["order"] == nil)
            app.perform("slice")
            await app.until("the slicer is ready") { app.screen == "import" && app.state["hasSlicer"] == .bool(true) }
            #expect(app.state["step"] == .string("saved"))
            app.perform("slice")
            await app.until("the presets are there") { app.state["slice"]?["presets"] != nil }
            app.perform("confirmSlice")
            await app.clock.advance(8)
            await app.until("the file is sliced") { app.state["sliced"] != nil }
            app.perform("close")
            await app.until("the library has the sliced file") {
                library(app).content.files.contains { $0.filename == "Drive gear.gcode.3mf" }
            }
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
