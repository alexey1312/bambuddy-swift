@testable import BambuddyAPI
import Foundation
import Testing

@Suite("Model link")
struct ModelLinkTests {
    @Test(arguments: [
        ("https://makerworld.com/en/models/40146", 40146, nil),
        ("makerworld.com/models/40146-benchy", 40146, nil),
        ("https://makerworld.com/en/models/123-name?from=search#profileId-456", 123, 456),
        ("HTTPS://www.MakerWorld.com/ru/models/7#profileId-8", 7, 8),
        ("Look at this lamp: https://makerworld.com/en/models/99-lamp.", 99, nil),
        ("Lamp:https://makerworld.com/en/models/99", 99, nil),
        ("“A box”\n(https://makerworld.com/en/models/5#profileId-6)", 5, 6),
        ("https://example.com/models/1 https://makerworld.com/models/2", 2, nil),
    ] as [(String, Int, Int?)])
    func accepted(text: String, model: Int, profile: Int?) {
        #expect(ModelLink.find(in: text) == .success(ModelLink(model: model, profile: profile)))
    }

    @Test(arguments: [
        "", "lamp", "https://makerworld.com/en", "https://makerworld.com/en/models/name",
        "http://makerworld.com/models/1", "https://makerworld.com.example.com/models/1",
        "https://notmakerworld.com/models/1", "https://makerworld.com@example.com/models/1",
        "https://user:secret@makerworld.com/models/1", "https://makerworld.com:8443/models/1",
        "https://makerworld.com/models/0", "https://makerworld.com/models/3d-printer",
        "javascript:https/makerworld.com/models/1",
    ])
    func refused(text: String) {
        #expect(ModelLink.find(in: text) == .failure(.notAModel))
    }

    @Test("The Chinese site has its own answer")
    func chinese() {
        #expect(ModelLink.find(in: "https://makerworld.com.cn/zh/models/1") == .failure(.chineseSite))
    }

    @Test("A page of the web view needs https")
    func page() {
        #expect(ModelLink(page: "https://makerworld.com/en/models/1") == ModelLink(model: 1))
        #expect(ModelLink(page: "makerworld.com/en/models/1") == nil)
        #expect(ModelLink(page: "https://makerworld.com/en/search/models?keyword=box") == nil)
    }

    @Test("The link of a profile gives the same profile")
    func url() {
        let link = ModelLink(model: 1, profile: 2)
        #expect(link.url?.absoluteString == "https://makerworld.com/models/1#profileId-2")
        #expect(link.url.flatMap { ModelLink(page: $0.absoluteString) } == link)
    }
}

@Suite("Model card")
struct ModelCardTests {
    private func card(_ json: String) throws -> ModelCard {
        try JSONDecoder().decode(ResolvedPayload.self, from: Data(json.utf8)).card
    }

    /// The field names come from the answer of a real server; the values are not real.
    @Test("All fields")
    func complete() throws {
        let card = try card("""
        {"model_id": 1, "profile_id": 22, "already_imported_library_ids": [5],
         "design": {"title": "Box", "coverUrl": "https://makerworld.bblmw.com/a.png", "license": "BY",
                    "designCreator": {"uid": 3, "name": "Ann"}},
         "instances": [
           {"id": 10, "profileId": 21, "title": "Slow", "isDefault": true},
           {"id": 11, "profileId": 22, "title": "Fast", "cover": "https://makerworld.bblmw.com/b.png",
            "prediction": 1895, "weight": 12,
            "instanceFilaments": [{"type": "PLA", "color": "#FFFFFF", "usedM": "3.82", "usedG": "12"}],
            "extention": {"modelInfo": {
              "compatibility": {"devModelName": "N2S", "devProductName": "A1", "nozzleDiameter": 0.4},
              "otherCompatibility": [{"devProductName": "P1S"}, {"devProductName": "A1"}],
              "plates": [{"index": 1}, {"index": 2}], "projectSettings": {"layerHeight": "0.25"}}}}]}
        """)
        #expect(card.name == "Box")
        #expect(card.author == "Ann")
        #expect(card.license == "BY")
        #expect(card.libraryFiles == [5])
        #expect(card.firstChoice == 22)
        let plate = try #require(card.plates.last)
        #expect(plate.printers == ["A1", "P1S"])
        #expect(plate.filaments == [ModelPlate.Filament(material: "PLA", color: "#FFFFFF", grams: 12)])
        #expect(plate.seconds == 1895)
        #expect(plate.count == 2)
        #expect(plate.layerHeight == 0.25)
    }

    @Test("Absent fields and unknown types")
    func lenient() throws {
        let card = try card("""
        {"model_id": 1, "design": {"title": 7, "license": {"code": "BY"}, "designCreator": []},
         "instances": [{"id": 1}, {"profileId": 2, "extention": "none", "instanceFilaments": 4}, null]}
        """)
        #expect(card.name == nil)
        #expect(card.license == nil)
        #expect(card.author == nil)
        #expect(card.plates.map(\.id) == [2])
        #expect(card.firstChoice == 2)
        #expect(try self.card(#"{"model_id": 1}"#).plates.isEmpty)
    }

    @Test("Only a sliced file can go to the queue", arguments: [
        ("a.3mf", false), ("a.stl", false), ("a.gcode", true), ("A.GCODE.3MF", true),
    ])
    func sliced(name: String, isSliced: Bool) {
        #expect(LibraryFile(id: 1, name: name).isSliced == isSliced)
    }
}

@Suite("Bambu Cloud and the session")
struct CloudSessionTests {
    /// Answers with a fixed status for each path.
    private struct Fixed: BambuddyTransport {
        let answers: [String: (Int, String)]

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            let path = request.url.path().replacingOccurrences(of: "/api/v1/", with: "")
            let (status, body) = answers[path] ?? (404, "{}")
            return HTTPResponse(status: status, body: Data(body.utf8))
        }

        func webSocket(_: URL) -> AsyncThrowingStream<String, any Error> {
            AsyncThrowingStream { $0.finish() }
        }

        func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
            nil
        }
    }

    private final class Count: @unchecked Sendable {
        private let lock = NSLock()
        private var number = 0
        var value: Int {
            lock.withLock { number }
        }

        func add() {
            lock.withLock { number += 1 }
        }
    }

    private func client(_ answers: [String: (Int, String)], _ ended: Count) throws -> BambuddyClient {
        try BambuddyClient(
            address: #require(ServerAddress("bambuddy.local")), credential: .token("test"),
            transport: Fixed(answers: answers), onSessionEnd: { ended.add() },
        )
    }

    private let refusal = (401, #"{"detail":"No"}"#)

    @Test("A 401 from Bambu Cloud keeps the session")
    func cloud() async throws {
        let ended = Count()
        let status = (200, #"{"has_cloud_token":true,"can_download":false,"sign_in_expired":true}"#)
        let client = try client(["makerworld/import": refusal, "makerworld/status": status], ended)
        await #expect(throws: APIError.cloudSignIn) { try await client.importModel(ModelLink(model: 1)) }
        #expect(ended.value == 0)
    }

    @Test("A 401 from Bambuddy ends the session")
    func session() async throws {
        let ended = Count()
        let client = try client(["makerworld/import": refusal, "makerworld/status": refusal], ended)
        await #expect(throws: APIError.unauthorized) { try await client.importModel(ModelLink(model: 1)) }
        #expect(ended.value == 1)
    }

    @Test("A 403 of an import keeps the reason of the server")
    func reason() async throws {
        let client = try client(["makerworld/import": (403, #"{"detail":"Needs points"}"#)], Count())
        await #expect(throws: APIError.rejected(status: 403, message: "Needs points")) {
            try await client.importModel(ModelLink(model: 1))
        }
    }
}
