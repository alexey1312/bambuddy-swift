import BambuddyAPI
@testable import BambuddyCore
import BambuddyDemo
import Foundation
import Testing

@MainActor
@Suite("Questions and orders for Siri")
struct VoiceTests {
    private func services(_ server: DemoServer, isSignedIn: Bool = true) throws -> AppServices {
        let address = try #require(ServerAddress("bambuddy.local:8000"))
        let session = isSignedIn ? SavedSession(address: address, credential: Credential.none) : nil
        return AppServices(transport: server, store: MemorySessionStore(session))
    }

    @Test("A model goes to the queue and waits for a person")
    func stage() async throws {
        let server = DemoServer(), services = try services(server)
        let file = try #require(await VoiceQuestions.files("", services).get().first)
        let order = try await VoiceQuestions.stage(file: file.id, printer: nil, services).get()
        #expect(order.file == file.title)
        let orders = await server.log.filter { $0.method != "GET" }
        #expect(orders.map(\.path) == ["queue/"])
        let body = try String(decoding: #require(orders.first?.body ?? nil), as: UTF8.self).filter { !$0.isWhitespace }
        #expect(body.contains(#""manual_start":true"#))
        #expect(body.contains(#""library_file_id":\#(file.id)"#))
        let session = try #require(services.store.load())
        let item = try await services.client(for: session).queue().first { $0.fileID == file.id }
        #expect(item?.needsManualStart == true)
    }

    @Test("An unclear or wrong order changes nothing")
    func wrongOrders() async throws {
        let server = DemoServer(), services = try services(server)
        let session = try #require(services.store.load())
        let client = services.client(for: session)
        let all = try await client.files()
        let raw = try #require(all.first { !$0.isSliced })
        let ready = try #require(all.first { $0.isSliced && $0.printerModel != nil })
        let other = try #require(try await client.printers().first { ready.fits($0) == false })
        #expect(await VoiceQuestions.stage(file: raw.id, printer: 1, services) == .failure(.noFile))
        #expect(await VoiceQuestions.stage(file: ready.id, printer: 99, services) == .failure(.noPrinter))
        #expect(await VoiceQuestions.stage(file: ready.id, printer: other.id, services)
            == .failure(.notFitting(file: ready.title, printer: other.name)))
        #expect(await server.log.allSatisfy { $0.method == "GET" })
        let nobody = try self.services(server, isSignedIn: false)
        #expect(await VoiceQuestions.files("", nobody) == .failure(.noSession))
    }

    @Test("The search for a model uses each word and only sliced files")
    func files() async throws {
        let services = try services(DemoServer())
        let all = try await VoiceQuestions.files("", services).get()
        #expect(!all.isEmpty && all.allSatisfy(\.isSliced))
        let found = try await VoiceQuestions.files("VASE spiral", services).get()
        #expect(!found.isEmpty && found.allSatisfy { $0.title.contains("Spiral vase") })
        #expect(try await VoiceQuestions.files("vase dragon", services).get().isEmpty)
    }

    @Test("The filament question understands a material, a color and a brand")
    func stock() async throws {
        let services = try services(DemoServer())
        let all = try await VoiceQuestions.stock("", services).get()
        let orange = try await VoiceQuestions.stock("orange PETG", services).get()
        #expect(!orange.spools.isEmpty && orange.spools.count < all.spools.count)
        #expect(orange.spools.allSatisfy { $0.material == "PETG" && $0.colorName == "Tangerine" })
        #expect(try await VoiceQuestions.stock("оранжевый петг", services).get() == orange)
        let brand = try await VoiceQuestions.stock("polymaker", services).get()
        #expect(!brand.spools.isEmpty && brand.spools.allSatisfy { $0.brand == "Polymaker" })
        #expect(try await VoiceQuestions.stock("pink TPU", services).get().grams == 0)
    }

    @Test("The history question gives the newest print first")
    func prints() async throws {
        let services = try services(DemoServer())
        let failed = try await VoiceQuestions.prints("failed", services).get()
        #expect(!failed.prints.isEmpty && failed.prints.allSatisfy { $0.result == .failed })
        let dates = failed.prints.compactMap(\.completedAt)
        #expect(dates == dates.sorted(by: >))
        #expect(try await VoiceQuestions.prints("dragon", services).get().prints.isEmpty)
    }
}
