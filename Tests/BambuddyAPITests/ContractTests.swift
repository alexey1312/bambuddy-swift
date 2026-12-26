@testable import BambuddyAPI
import Foundation
import Testing

private let environment = ProcessInfo.processInfo.environment

/// Runs the client against a real Bambuddy server on this machine. See docs/testing.md.
@Suite(.serialized, .enabled(if: environment["CONTRACT_SERVER"] != nil), .timeLimit(.minutes(1)))
struct ContractTests {
    func client(_ credential: Credential = .none) throws -> BambuddyClient {
        let address = try #require(ServerAddress(environment["CONTRACT_SERVER"] ?? ""))
        try #require(["127.0.0.1", "localhost"].contains(address.url.host() ?? ""))
        return BambuddyClient(address: address, credential: credential, transport: URLSessionTransport())
    }

    /// Reads and changes each thing that the app uses.
    func checkEverything(_ client: BambuddyClient) async throws {
        let printer = try #require(try await client.printers().first { $0.name == "Contract printer" })

        func wait(_ condition: (PrinterStatus) -> Bool) async throws -> PrinterStatus {
            for _ in 0 ..< 60 {
                let status = try await client.status(of: printer.id)
                if condition(status) {
                    return status
                }
                try await Task.sleep(for: .milliseconds(200))
            }
            Issue.record("The status did not change")
            return try await client.status(of: printer.id)
        }

        let status = try await wait { $0.phase == .printing }
        #expect(status.jobName == "Contract vase")
        #expect(status.progress == 46)
        #expect(status.layer == 142 && status.totalLayers == 310)
        #expect(status.nozzle?.target == 220)
        #expect(status.units.first?.slots.count == 4)
        #expect(status.activeSlot == 0)

        try await client.pause(printer.id)
        _ = try await wait { $0.phase == .paused }
        try await client.resume(printer.id)
        _ = try await wait { $0.phase == .printing }
        let light = status.isLightOn ?? false
        try await client.setLight(!light, printer: printer.id)
        _ = try await wait { $0.isLightOn == !light }
        let speed: PrintSpeed = status.speed == .sport ? .standard : .sport
        try await client.setSpeed(speed, printer: printer.id)
        _ = try await wait { $0.speed == speed }

        let queue = try await client.queue().filter { $0.status == .pending }
        #expect(queue.count >= 2)
        let reversed = queue.reversed().enumerated().map { (id: $1.id, position: $0 + 1) }
        try await client.reorderQueue(reversed)
        let after = try await client.queue().filter { $0.status == .pending }.sorted { $0.position < $1.position }
        #expect(after.map(\.id) == reversed.map(\.id))

        let archive = try await client.archive(limit: 30, offset: 0)
        let print = try #require(archive.first)
        #expect(try await client.searchArchive("vase", limit: 50, offset: 0).contains { $0.name.contains("vase") })
        #expect(try await client.setFavorite(!print.isFavorite, print: print.id).isFavorite == !print.isFavorite)
        #expect(try await !client.archiveImage(print.id).isEmpty)

        try await client.printAgain(print.id, printer: printer.id)
        let added = try #require(try await client.queue().filter { $0.status == .pending }.max { $0.id < $1.id })
        #expect(added.archiveID == print.id)
        try await client.removeQueueItem(added.id)
        #expect(try await !client.queue().contains { $0.id == added.id })

        let spools = try await client.spools()
        let limit = try await client.lowStockLimit() ?? Spool.defaultLowPercent
        #expect(spools.count == 2)
        #expect(spools.filter { $0.isLow(serverLimit: limit) }.map(\.colorName) == ["Tangerine"])

        try await checkSlots(client, status, printer.id, spools)
        try await checkLibrary(client)

        try await checkUpload(client)

        var hasStatus = false
        for try await event in try await client.events() {
            if case let .status(id, _) = event, id == printer.id {
                hasStatus = true
                break
            }
        }
        #expect(hasStatus)
    }

    /// The server ignores the printer for 3 seconds, so an earlier status proves nothing.
    private func checkPrintChecks(_ client: BambuddyClient, _ printer: Int) async throws {
        func change(_ check: PrintCheck, _ isOn: Bool, _ sensitivity: CheckSensitivity) async throws {
            try await client.setCheck(check, isOn: isOn, sensitivity: sensitivity, printer: printer)
        }
        func confirmed() async throws -> PrintChecks? {
            try await Task.sleep(for: .seconds(4))
            try await client.refreshStatus(of: printer)
            try await Task.sleep(for: .seconds(1))
            return try await client.status(of: printer).checks
        }
        try await change(.firstLayer, false, .medium)
        try await change(.spaghetti, false, .high)
        let off = try await confirmed()
        #expect(off == PrintChecks(firstLayer: false, spaghetti: false, sensitivity: .high))
        try await change(.firstLayer, true, .high)
        try await change(.spaghetti, true, .medium)
        let on = try await confirmed()
        #expect(on == PrintChecks(firstLayer: true, spaghetti: true, sensitivity: .medium))
    }

    /// The simulated printer has a filament in the first slot. The test leaves the slots without spools.
    private func checkSlots(
        _ client: BambuddyClient, _ status: PrinterStatus, _ printer: Int, _ spools: [Spool],
    ) async throws {
        let slots = try #require(status.units.first?.slots)
        let first = try #require(status.place(of: slots[0].id, printer: printer))
        let second = try #require(status.place(of: slots[1].id, printer: printer))
        let spool = try #require(spools.first)
        #expect(try await !client.usesSpoolman())
        #expect(try await client.slotAssignments().isEmpty)
        #expect(try await client.assign(spool: spool.id, to: first) == .sent)
        #expect(try await client.slotAssignments().map(\.place) == [first])
        // A spool is in one slot only.
        _ = try await client.assign(spool: spool.id, to: second)
        let assignments = try await client.slotAssignments()
        #expect(assignments.map(\.place) == [second])
        #expect(assignments.first?.spool.id == spool.id)
        try await client.unassign(second)
        try await client.unassign(second)
        #expect(try await client.slotAssignments().isEmpty)
        try await checkPrintChecks(client, printer)
        try await checkCalibration(client, printer)
        try await checkTimelapse(client)
        #expect(try await client.checksFirmware() == false)
        #expect(try await client.firmware(of: printer).latest == nil)
    }

    /// Each test sends a different content. The test removes its files.
    private func checkUpload(_ client: BambuddyClient) async throws {
        try await checkProjects(client)
        let source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: source) }
        try Data("solid \(UUID().uuidString)\nendsolid\n".utf8).write(to: source)
        let name = "Contract куб.stl"
        let first = try await client.upload(UploadBody(source: source, name: name), folder: nil) { _ in }
        let second = try await client.upload(UploadBody(source: source, name: name), folder: nil) { _ in }
        #expect(first.sameAs == nil)
        #expect(second.sameAs == first.id)
        let stored = try #require(try await client.files().first { $0.id == first.id })
        #expect(stored.filename == name)
        #expect(try stored.bytes == Data(contentsOf: source).count)
        #expect(stored.canSlice)
        try await client.removeFile(first.id)
        try await client.removeFile(second.id)
        for (name, folder) in [("a.gcode", nil), ("a.3mf", nil), ("a?.stl", nil), ("a.stl", 999_999)] as [(
            String,
            Int?
        )] {
            await #expect(throws: APIError.self, "\(name)") {
                _ = try await client.upload(UploadBody(source: source, name: name), folder: folder) { _ in }
            }
        }
        #expect(try await !client.files().contains { $0.filename.hasPrefix("a") })
    }

    /// A project above this one, its queue and its events.
    private func checkPlan(_ client: BambuddyClient, _ id: Int) async throws {
        var change = ProjectChange()
        change.name = "Contract above"
        let above = try await client.addProject(change)
        change = ProjectChange()
        change.parent = .set(above.id)
        #expect(try await client.changeProject(id, change).parentID == above.id)
        change.parent = .set(id)
        let circle = change
        await #expect(throws: APIError.self) { _ = try await client.changeProject(above.id, circle) }
        #expect(try await client.project(above.id).costs != nil)
        change.parent = .clear
        #expect(try await client.changeProject(id, change).parentID == nil)
        if let item = try await client.queue().first(where: { $0.status == .pending }) {
            #expect(try await client.addQueueItem(item.id, toProject: above.id))
            let own = try await client.queue(ofProject: above.id)
            #expect(own.map(\.id) == [item.id])
            let events = try await client.events(ofProject: above.id)
            #expect(events.contains { $0.kind == .queued })
        }
        let events = try await client.events(ofProject: id)
        #expect(events.contains { $0.kind == .created })
        try await client.deleteProject(above.id)
    }

    /// The test removes its projects.
    private func checkProjects(_ client: BambuddyClient) async throws {
        var change = ProjectChange()
        (change.name, change.color, change.notes, change.partGoal) = ("Contract", "22B69E", "Lamp", 4)
        (change.tags, change.dueDay) = (.set("a, b"), .set("2026-12-31"))
        (change.link, change.budget) = (.set("https://example.com"), .set(20.5))
        let new = try await client.addProject(change)
        #expect(new.tags == ["a", "b"] && new.dueDay == "2026-12-31" && new.budget == 20.5 && new.color == "22B69E")
        #expect(try #require(new.progress) == (0, 4))
        change = ProjectChange()
        (change.tags, change.dueDay, change.link, change.budget) = (.clear, .clear, .clear, .clear)
        (change.status, change.notes) = (.completed, "")
        let old = try await client.changeProject(new.id, change)
        #expect(old.tags.isEmpty && old.dueDay == nil && old.link == nil && old.budget == nil && old.notes == nil)
        #expect(old.status == .completed && old.name == "Contract" && old.partGoal == 4)
        #expect(try await client.projects().contains { $0.id == new.id && $0.status == .completed })

        var part = PartChange()
        (part.name, part.needed, part.price, part.link) = ("Screw", 12, 0.1, "https://example.com")
        let screw = try await client.addPart(part, toProject: new.id)
        #expect(screw.needed == 12 && screw.acquired == 0 && screw.price == 0.1)
        part = PartChange()
        (part.acquired, part.price, part.link) = (12, 0, "")
        let full = try await client.changePart(screw.id, ofProject: new.id, part)
        #expect(full.isComplete && full.price == nil && full.link == nil && full.name == "Screw")
        #expect(try await client.parts(ofProject: new.id) == [full])
        try await client.deletePart(screw.id, ofProject: new.id)
        #expect(try await client.parts(ofProject: new.id).isEmpty)

        // The server skips a print that it does not have, or that the account may not change.
        #expect(try await !client.addPrint(999_999, toProject: new.id))
        if let print = try await client.archive(limit: 1, offset: 0).first {
            #expect(try await client.addPrint(print.id, toProject: new.id))
            #expect(try await client.prints(ofProject: new.id).first?.projectID == new.id)
            #expect(try await client.removePrint(print.id, fromProject: new.id))
        }
        #expect(try await client.prints(ofProject: new.id).isEmpty)
        try await checkPlan(client, new.id)
        try await checkCopies(client, new.id)
        try await client.deleteProject(new.id)
        await #expect(throws: APIError.self) { _ = try await client.project(new.id) }
    }

    /// These requests change nothing.
    private func checkLibrary(_ client: BambuddyClient) async throws {
        _ = try await client.virtualPrinters()
        _ = try await client.pendingUploads()
        let folders = try await client.folders()
        let files = try await client.files()
        for folder in folders {
            #expect(try await client.files(folder: folder.id).allSatisfy { $0.folderID == folder.id })
        }
        #expect(Set(files.compactMap(\.folderID)).isSubset(of: Set(folders.map(\.id))))
    }

    /// The simulated printer accepts one code and each serial number.
    private func checkSetup(_ client: BambuddyClient) async throws {
        #expect(try await client.rights().allows(.createPrinter))
        _ = try await client.searchPlace()
        // A subnet with one address of this machine: no other device gets a request.
        try await client.startScan(#require(Subnet("127.0.0.1/32")))
        for _ in 0 ..< 40 where try await client.scanProgress().isRunning {
            try await Task.sleep(for: .milliseconds(200))
        }
        try await client.stopSearch(isScan: true)
        _ = try await client.foundPrinters()

        let serial = "00M00A" + String(Int.random(in: 100_000_000 ... 999_999_999))
        var printer = NewPrinter(
            name: "New contract printer", address: "127.0.0.1", serial: serial, code: Secret("87654321"), model: "X1C",
        )
        #expect(try await client.check(printer).problem == .wrongCode)
        await #expect(throws: APIError.self) { _ = try await client.create(printer) }
        #expect(try await !client.knownPrinters().contains { $0.serial == serial })

        printer.code = Secret("12345678")
        let check = try await client.check(printer)
        #expect(check.problem == nil)
        // The simulated printer has no file server and no camera.
        #expect(check.warnings == [.files, .camera])
        let id = try await client.create(printer)
        let known = try await client.knownPrinters().filter { $0.serial == serial }
        #expect(known == [KnownPrinter(id: id, address: "127.0.0.1", serial: serial)])
        await #expect(throws: APIError.self) { _ = try await client.create(printer) }

        printer.address = "127.0.0.2"
        #expect(try await client.check(printer).problem == .noAnswer)
    }

    @Test(.enabled(if: environment["CONTRACT_USER"] == nil))
    func newPrinterOnOpenServer() async throws {
        try await checkSetup(client())
    }

    @Test(.enabled(if: environment["CONTRACT_KEY"] != nil))
    func newPrinterWithAccount() async throws {
        let key = try client(.apiKey(environment["CONTRACT_KEY"] ?? ""))
        #expect(try await !key.rights().allows(.createPrinter))
        #expect(try await !key.rights().allows(.findPrinters))
        await #expect(throws: APIError.forbidden) { _ = try await key.searchPlace() }
        let answer = try await client().login(
            username: environment["CONTRACT_USER"] ?? "", password: environment["CONTRACT_PASSWORD"] ?? "",
        )
        guard case let .signedIn(token) = answer else {
            Issue.record("The server asks for a code")
            return
        }
        try await checkSetup(client(.token(token)))
    }

    @Test(.enabled(if: environment["CONTRACT_USER"] == nil))
    func openServer() async throws {
        let client = try client()
        #expect(try await client.authStatus().isEnabled == false)
        try await checkEverything(client)
    }

    @Test(.enabled(if: environment["CONTRACT_USER"] != nil))
    func password() async throws {
        let guest = try client()
        #expect(try await guest.authStatus().isEnabled)
        await #expect(throws: APIError.unauthorized) { _ = try await guest.printers() }
        await #expect(throws: (any Error).self) { _ = try await guest.login(username: "contract", password: "wrong") }
        let answer = try await guest.login(
            username: environment["CONTRACT_USER"] ?? "", password: environment["CONTRACT_PASSWORD"] ?? "",
        )
        guard case let .signedIn(token) = answer else {
            Issue.record("The server asks for a code")
            return
        }
        try await checkEverything(client(.token(token)))
    }

    @Test(.enabled(if: environment["CONTRACT_KEY"] != nil))
    func apiKey() async throws {
        try await checkEverything(client(.apiKey(environment["CONTRACT_KEY"] ?? "")))
    }
}
