@testable import BambuddyAPI
import Foundation
import Testing

/// Answers each request with one text and keeps the request.
private final class OneAnswer: BambuddyTransport, @unchecked Sendable {
    let answer: HTTPResponse
    private(set) var request: HTTPRequest?

    init(_ text: String, status: Int = 200) {
        answer = HTTPResponse(status: status, body: Data(text.utf8))
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        self.request = request
        return answer
    }

    func upload(
        _: HTTPRequest, from _: URL, progress _: @escaping @Sendable (Double) -> Void,
    ) async throws -> HTTPResponse {
        answer
    }

    func webSocket(_: URL) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
        nil
    }
}

@Suite("Layers and slice settings of the API")
struct LayersTests {
    private func client(_ transport: OneAnswer) throws -> BambuddyClient {
        try BambuddyClient(
            address: #require(ServerAddress("bambuddy.local:8000")),
            credential: Credential.none,
            transport: transport,
        )
    }

    @Test("The G-code goes through a file that does not stay")
    func gcode() async throws {
        let transport = OneAnswer("G1 X1")
        let copy = try await client(transport).gcode(of: .file(7), plate: 2, progress: { _, _ in }, read: { file in
            let copy = try Data(contentsOf: file)
            #expect(copy == Data("G1 X1".utf8))
            return file
        })
        #expect(!FileManager.default.fileExists(atPath: copy.path))
        #expect(transport.request?.url.path() == "/api/v1/library/files/7/gcode")
        #expect(transport.request?.url.query() == "plate=2")
    }

    @Test("A refused G-code is an error and leaves no file")
    func refused() async throws {
        let client = try client(OneAnswer(#"{"detail":"No G-code"}"#, status: 404))
        await #expect(throws: APIError.rejected(status: 404, message: "No G-code")) {
            try await client.gcode(of: .file(7), plate: nil, progress: { _, _ in }, read: { _ in })
        }
    }

    @Test("The values of a profile are texts and lists, and a different form does not hide them")
    func values() async throws {
        let transport = OneAnswer(
            #"{"resolved":true,"values":{"wall_loops":"2","outer_wall_speed":["200","500"],"new":{"a":1}}}"#,
        )
        let preset = SlicePreset(source: "standard", id: "0.20mm", name: "0.20mm")
        let values = try await client(transport).processValues(preset)
        #expect(values == ProcessValues(["wall_loops": .one("2"), "outer_wall_speed": .list(["200", "500"])]))
    }

    @Test("A profile that the server does not know has no values")
    func unresolved() async throws {
        let transport = OneAnswer(#"{"resolved":false,"values":{},"reason":"not_found"}"#)
        let values = try await client(transport).processValues(SlicePreset(source: "s", id: "1", name: "1"))
        #expect(values == nil)
    }

    @Test("The changes of the author come with the plates")
    func project() async throws {
        let transport = OneAnswer(
            #"{"plates":[{"index":1}],"design_overrides":[{"key":"enable_support","value":"1"},{"key":"x"}]}"#,
        )
        let facts = try await client(transport).project(.file(1))
        #expect(facts.plates.map(\.id) == [1])
        #expect(facts.changes == ProcessValues(["enable_support": .one("1")]))
    }

    @Test("The changes go in the order only with the profiles", arguments: [true, false])
    func order(usesFile: Bool) throws {
        let preset = SlicePreset(source: "s", id: "1", name: "1")
        let order = SliceOrder(
            printer: preset, process: preset, filaments: [preset], usesFileSettings: usesFile,
            overrides: ["wall_loops": .one("4"), "outer_wall_speed": .list(["100"])],
        )
        let data = try JSONEncoder().encode(order.body)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let sent = body["process_overrides"] as? [String: Any]
        #expect((sent == nil) == usesFile)
        if !usesFile {
            #expect(sent?["wall_loops"] as? String == "4")
            #expect(sent?["outer_wall_speed"] as? [String] == ["100"])
        }
    }

    @Test("A job says that the server used the settings of the file", arguments: [true, false])
    func job(used: Bool) throws {
        let result = #"{"library_file_id":2,"used_embedded_settings":\#(used)}"#
        let text = #"{"job_id":1,"status":"completed","result":\#(result)}"#
        let job = try JSONDecoder().decode(SliceJob.self, from: Data(text.utf8))
        #expect(job.usedFileSettings == used)
        #expect(try JSONDecoder().decode(SliceJob.self, from: Data(#"{"job_id":1}"#.utf8)).usedFileSettings == false)
    }
}
