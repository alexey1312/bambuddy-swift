import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    /// The menu of the icon, the search of the phone and Siri open these places.
    @MainActor
    @Suite("Places of the app")
    struct PlaceTests {
        private func snapshot(_ id: Int, _ name: String, _ phase: PrinterPhase, job: String?) -> PrinterSnapshot {
            var status = PrinterStatus()
            status.phase = phase
            status.jobName = job
            return PrinterSnapshot(printer: Printer(id: id, name: name, model: "P1S"), status: status)
        }

        @Test("A place opens its section and sends no command", arguments: [
            (AppPlace.queue, Section.queue), (.scan, .filament), (.sendFile, .models), (.model(id: 201), .models),
        ])
        func opens(place: AppPlace, section: Section) async throws {
            let app = await Driver()
            let main = try #require(app.app.main)
            app.perform("openSettings")
            app.app.send(.openPlace(place))
            await app.until("the section is open") { main.state.section == section }
            #expect(!main.state.isSettingsOpen)
            #expect(main.scan.state.isOpen == (place == .scan))
            #expect(main.upload.state.isChoosing == (place == .sendFile))
            #expect(await app.server.log.allSatisfy { $0.method == "GET" })
        }

        @Test("A place waits for the sign-in")
        func waits() async throws {
            let app = await Driver(signedIn: false)
            app.app.send(.openPlace(.queue))
            #expect(app.app.state.place == .queue)
            let address = try #require(ServerAddress("bambuddy.local:8000"))
            app.app.send(.adopt(SavedSession(address: address, credential: Credential.none)))
            await app.until("the queue is open") { app.app.main?.state.section == .queue }
            #expect(app.app.state.place == nil)
        }

        @Test("A place stays when the session ended before the first answer")
        func ended() async throws {
            let app = await Driver(signedIn: false)
            await app.server.setAccess(.password(username: "maker", password: "test-value", code: nil))
            let address = try #require(ServerAddress("bambuddy.local:8000"))
            app.app.send(.adopt(SavedSession(address: address, credential: .token("old"))))
            app.app.send(.openPlace(.queue))
            #expect(app.app.state.openedPlace == .queue)
            await app.until("the app asks for the sign-in") { app.screen == "connection" }
            #expect(app.app.state.place == .queue)
        }

        @Test("A model opens from each page of the section")
        func model() async throws {
            let app = await Driver()
            let main = try #require(app.app.main)
            app.openSite()
            app.app.send(.openPlace(.model(id: 201)))
            await app.until("the model is open") { main.library.state.openedFile?.id == 201 }
            #expect(main.state.modelsPage == .library)
            app.app.send(.openPlace(.model(id: 987)))
            await app.until("a missing model opens nothing") { main.library.state.openedFile == nil }
        }

        @Test("An open scanner keeps its result")
        func scanner() async throws {
            let app = await Driver()
            let main = try #require(app.app.main)
            app.app.send(.openPlace(.scan))
            await app.until("the scanner is open") { main.scan.state.isOpen }
            main.scan.send(.report(.noPermission))
            app.open("queue")
            app.app.send(.openPlace(.scan))
            await app.until("the section is open") { main.state.section == .filament }
            #expect(main.scan.state.problem == .noPermission)
        }

        @Test("A different place closes the scanner", arguments: [AppPlace.queue, .sendFile, .model(id: 201)])
        func leavesScanner(place: AppPlace) async throws {
            let app = await Driver()
            let main = try #require(app.app.main)
            app.app.send(.openPlace(.scan))
            await app.until("the scanner is open") { main.scan.state.isOpen }
            app.app.send(.openPlace(place))
            await app.until("the scanner is closed") { !main.scan.state.isOpen }
            app.app.send(.openPlace(.scan))
            await app.until("the scanner is open") { main.scan.state.isOpen }
            app.app.send(.openPrinter(1))
            await app.until("the printer is open") { !main.scan.state.isOpen && main.printers.state.chosen == 1 }
        }

        @Test("The choice of a file ends with a file or without one, and an open upload stays")
        func choice() async throws {
            let app = await Driver()
            let main = try #require(app.app.main)
            app.perform("chooseFile")
            #expect(main.upload.state.isChoosing)
            app.perform("cancelChoice")
            #expect(!main.upload.state.isChoosing)
            app.perform("chooseFile")
            app.app.send(.openPlace(.queue))
            await app.until("the choice is closed") { !main.upload.state.isChoosing }
            app.open("models")
            app.perform("chooseFile")
            app.perform("selectFile", .object(["path": .string("/no/file.3mf")]))
            #expect(!main.upload.state.isChoosing && main.upload.state.isOpen)
            app.app.send(.openPlace(.sendFile))
            await app.until("the section is open") { main.state.section == .models }
            #expect(!main.upload.state.isChoosing && main.upload.state.isOpen)
        }

        @Test("The menu starts with the print that needs a person")
        func menu() {
            let printers = [
                snapshot(1, "A", .printing, job: "Vase"), snapshot(2, "B", .paused, job: "Box"),
                snapshot(3, "C", .idle, job: nil),
            ]
            let items = IconMenuItem.items(printers)
            #expect(items.map(\.kind) == [.print, .scan, .queue, .sendFile])
            #expect(items[0].printer == 2 && items[0].job == "Box")
            #expect(IconMenuItem.items([printers[2]]).map(\.kind) == [.scan, .queue, .sendFile])
            #expect(IconMenuItem.items([printers[2]], hasIcons: true).map(\.kind) == [.scan, .queue, .sendFile, .icon])
            #expect(IconMenuItem.items(printers, hasIcons: true).map(\.kind) == [.print, .scan, .queue, .sendFile])
            #expect(IconMenuItem.items([snapshot(4, "D", .finished, job: "Vase")]).count == 3)
        }

        @Test("An item of the menu opens its place")
        func actions() async throws {
            let app = await Driver()
            let main = try #require(app.app.main)
            try app.app.send(#require(IconMenuItem(kind: .print, printer: 2).action))
            await app.until("the printer is open") { main.printers.state.chosen == 2 }
            try app.app.send(#require(IconMenuItem(kind: .queue).action))
            await app.until("the queue is open") { main.state.section == .queue }
            #expect(IconMenuItem(kind: .print).action == nil)
        }
    }
}
