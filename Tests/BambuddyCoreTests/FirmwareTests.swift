import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("Firmware")
    struct FirmwareTests {
        private func open(
            _ id: Int = 2, _ change: @escaping @Sendable (inout DemoFirmware) -> Void = { _ in },
        ) async throws -> (Driver, PrinterDetailModel, FirmwareModel) {
            let app = await Driver()
            await app.server.setFirmware(change)
            app.perform("openPrinter", id: id)
            let detail = try #require(app.app.main?.printers.detail)
            await app.until("the server answered") {
                detail.firmware.state.info != nil && !detail.firmware.state.isLoading
            }
            return (app, detail, detail.firmware)
        }

        @Test("A newer version comes with its notes, and the app sends no other request about a firmware")
        func newer() async throws {
            let (app, detail, model) = try await open()
            #expect(model.state.version == "01.08.02.00")
            #expect(model.state.news == .newer)
            #expect(model.state.info?.latest == "01.09.00.00")
            #expect(model.state.info?.notes?.contains("first layer") == true)
            detail.send(.openPanel(.firmware))
            app.perform("refreshFirmware")
            await app.until("the second answer is there") { !model.state.isLoading }
            let requests = await app.server.log.filter { $0.path.hasPrefix("firmware") }
            #expect(requests.count == 2)
            #expect(requests.allSatisfy { $0.method == "GET" && $0.path == "firmware/updates/2" })
        }

        @Test("After the installation on the display, the version is current without a new answer")
        func installed() async throws {
            let (app, _, model) = try await open()
            await app.server.change(printer: 2) { $0.firmware = "01.09.00.00" }
            await app.until("the version is current") { model.state.news == .current }
        }

        @Test("When the check is off, the app shows the version and says that nobody looks for a new one")
        func off() async throws {
            let (_, _, model) = try await open { $0.isChecked = false }
            #expect(model.state.version == "01.08.02.00")
            #expect(model.state.news == .off)
        }

        @Test("When the server does not get the newest version, the app does not say that the firmware is current")
        func unknown() async throws {
            let (_, _, model) = try await open { $0.latest = nil }
            #expect(model.state.news == .unknown)
        }

        @Test("An error of the server shows no message, and the version of the printer stays")
        func failure() async throws {
            let app = await Driver()
            await app.server.fail("firmware/updates/2", status: 500)
            app.perform("openPrinter", id: 2)
            let model = try #require(app.app.main?.printers.detail?.firmware)
            await app.until("the request ended") { !model.state.isLoading }
            #expect(model.state.version == "01.08.02.00")
            #expect(model.state.news == .unknown)
        }

        @Test("An offline printer also opens the page of its firmware")
        func offline() async throws {
            let (app, detail, model) = try await open()
            await app.server.change(printer: 2) { $0.activity = .offline }
            await app.until("the printer is offline") { detail.state.status.phase == .offline }
            detail.send(.openPanel(.firmware))
            #expect(detail.state.panel == .firmware)
            #expect(model.state.version == "01.08.02.00")
        }
    }
}
