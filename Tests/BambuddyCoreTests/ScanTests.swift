import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Scan of a spool")
    struct ScanTests {
        private func scanner() async throws -> (Driver, ScanModel) {
            let app = await Driver()
            app.open("filament")
            app.perform("openScan")
            let scan = try #require(app.app.main?.scan)
            #expect(scan.state.isOpen)
            return (app, scan)
        }

        /// A different program of the same person.
        private func client(_ app: Driver) -> BambuddyClient {
            BambuddyClient(
                address: ServerAddress("bambuddy.local:8000")!, credential: Credential.none, transport: app.server,
            )
        }

        @Test("The number of a tag has one form", arguments: [
            ("04:a1:b2:c3:d4:e5:f6", "04A1B2C3D4E5F6"), ("3a-7b-8c-9d", "3A7B8C9D"),
            ("00000000", nil), ("3A7B", nil), ("3A7B8C9G", nil), ("3A7B8C9D0", nil), ("", nil),
        ] as [(String, String?)])
        func number(_ text: String, _ expected: String?) {
            #expect(SpoolTag(text)?.number == expected)
            #expect(SpoolTag(bytes: Data([0x04, 0xA1, 0xB2, 0x0C]))?.number == "04A1B20C")
        }

        @Test("Only the address of a label is a label", arguments: [
            ("http://192.168.1.20:8000/inventory?spool=7", 7), ("https://home.example/bambuddy/inventory?spool=12", 12),
            ("https://home.example/inventory", nil), ("https://home.example/archive?spool=7", nil),
            ("https://home.example/inventory?spool=-1", nil), ("WIFI:S:home;;", nil), ("spool=7", nil), ("", nil),
        ] as [(String, Int?)])
        func label(_ text: String, _ expected: Int?) {
            #expect(SpoolLabel(text)?.spool == expected)
        }

        @Test("A label opens its spool, and the button opens its form")
        func code() async throws {
            let (app, scan) = try await scanner()
            app.perform("readCode", text: "https://other.example/inventory?spool=2")
            await app.until("the spool is found") { scan.state.spool?.id == 2 }
            #expect(scan.state.otherHost == "other.example")
            #expect(scan.state.successes == 1)
            await app.until("the inventory is loaded") { app.app.main?.filament.state.hasLoaded == true }
            app.perform("openScannedSpool")
            await app.until("the form is open") { app.app.main?.filament.state.draft?.id == 2 }
            #expect(!scan.state.isOpen)
        }

        @Test("The scanner continues after a different code, and says that a spool is not there")
        func otherCodes() async throws {
            let (app, scan) = try await scanner()
            app.perform("readCode", text: "https://example.com")
            #expect(scan.state.problem == .otherCode)
            #expect(scan.state.result == nil)
            app.perform("readCode", text: "http://bambuddy.local/inventory?spool=999")
            await app.until("the answer is there") { scan.state.result == .noSpool(999) }
            #expect(scan.state.problem == nil)
            app.perform("scanAgain")
            #expect(scan.state.isOpen)
            #expect(scan.state.result == nil)
        }

        @Test("A new tag gets a spool, and the next scan finds it")
        func newTag() async throws {
            let (app, scan) = try await scanner()
            app.perform("readTag", text: "04:A1:B2:C3:D4:E5:F6")
            let tag = try #require(SpoolTag("04A1B2C3D4E5F6"))
            await app.until("the tag is new") { scan.state.result == .newTag(tag) }
            app.perform("selectSpool", id: 3)
            app.perform("linkTag")
            await app.until("the tag has a spool") { scan.state.result == .spool(3) }
            app.perform("scanAgain")
            app.perform("readTag", text: "04A1B2C3D4E5F6")
            await app.until("the spool is found") { scan.state.spool?.id == 3 }
            #expect(scan.state.otherHost == nil)
        }

        @Test("The phone reads the start of the number that the printer reports")
        func shortNumber() async throws {
            let (app, scan) = try await scanner()
            let client = client(app)
            _ = try await client.link(#require(SpoolTag("3A7B8C9D00000100")), to: 1)
            app.perform("readTag", text: "3A7B8C9D")
            await app.until("the spool is found") { scan.state.spool?.id == 1 }
            // A long number needs an equal one.
            let spool = Spool(id: 1, material: "PLA")
            #expect(SpoolTag("3A7B8C9D")?.isTag(of: spool) == false)
        }

        @Test("The app asks before it takes a tag from a different spool")
        func move() async throws {
            let (app, scan) = try await scanner()
            app.perform("readTag", text: "04A1B2C3D4E5F6")
            await app.until("the tag is new") { scan.state.result != nil }
            // Somebody was faster.
            _ = try await client(app).link(#require(SpoolTag("04A1B2C3D4E5F6")), to: 1)
            app.perform("selectSpool", id: 2)
            app.perform("linkTag")
            await app.until("the question is open") { scan.state.question?.owner == 1 }
            app.perform("cancelTagMove")
            #expect(scan.state.question == nil)
            app.perform("linkTag")
            await app.until("the question is open again") { scan.state.question != nil }
            app.perform("confirmTagMove")
            await app.until("the tag has a new spool") { scan.state.result == .spool(2) }
            #expect(try await client(app).spools().first { $0.id == 1 }?.tag == nil)
        }

        @Test("The server does not move a tag to a spool that has one")
        func moveToTagged() async throws {
            let (app, scan) = try await scanner()
            let client = client(app)
            _ = try await client.link(#require(SpoolTag("3A7B8C9D00000100")), to: 2)
            app.perform("readTag", text: "04A1B2C3D4E5F6")
            await app.until("the tag is new") { scan.state.result != nil }
            _ = try await client.link(#require(SpoolTag("04A1B2C3D4E5F6")), to: 1)
            app.perform("selectSpool", id: 2)
            app.perform("linkTag")
            await app.until("the question is open") { scan.state.question != nil }
            app.perform("confirmTagMove")
            await app.until("the reason is there") { scan.state.error != nil }
            #expect(scan.state.question == nil)
            #expect(try await client.spools().first { $0.id == 1 }?.tag != nil)
        }

        @Test("Without an answer the app keeps the code and asks again")
        func offline() async throws {
            let (app, scan) = try await scanner()
            await app.server.setOffline(true)
            app.perform("readCode", text: "http://bambuddy.local/inventory?spool=2")
            await app.until("the error is there") { scan.state.error?.kind == .unreachable }
            #expect(!scan.state.isScanning)
            await app.server.setOffline(false)
            app.perform("retryScan")
            await app.until("the spool is found") { scan.state.spool?.id == 2 }
            #expect(scan.state.error == nil)
        }
    }
}
