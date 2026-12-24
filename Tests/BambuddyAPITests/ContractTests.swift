import BambuddyAPI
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
        let printer = try #require(try await client.printers().first)
        #expect(printer.name == "Contract printer")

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

        try await checkLibrary(client)

        var hasStatus = false
        for try await event in try await client.events() {
            if case let .status(id, _) = event, id == printer.id {
                hasStatus = true
                break
            }
        }
        #expect(hasStatus)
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
