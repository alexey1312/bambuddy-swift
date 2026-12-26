@testable import BambuddyAPI
import Foundation
import Testing

/// The simulated servers of the tests take an upload as a usual request.
extension BambuddyTransport {
    func upload(
        _ request: HTTPRequest, from file: URL, progress: @escaping @Sendable (Double) -> Void,
    ) async throws -> HTTPResponse {
        var request = request
        request.body = try Data(contentsOf: file)
        progress(1)
        return try await send(request)
    }
}

@Suite("Upload of a file")
struct UploadTests {
    private actor Recorder: BambuddyTransport {
        private(set) var requests: [HTTPRequest] = []
        private let status: Int

        init(status: Int = 200) {
            self.status = status
        }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            requests.append(request)
            return HTTPResponse(status: status, body: Data(#"{"id": 7, "duplicate_of": 3}"#.utf8))
        }

        nonisolated func webSocket(_: URL) -> AsyncThrowingStream<String, any Error> {
            AsyncThrowingStream { $0.finish() }
        }

        nonisolated func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
            nil
        }
    }

    static let zip = Data([0x50, 0x4B, 0x03, 0x04, 0x00])

    private func client(_ transport: Recorder) throws -> BambuddyClient {
        try BambuddyClient(
            address: #require(ServerAddress("http://printer.local:8000")),
            credential: .none,
            transport: transport,
        )
    }

    private func source(_ data: Data) throws -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: file)
        return file
    }

    @Test("The body has the name and all bytes of the file")
    func form() async throws {
        let transport = Recorder()
        // More than one part of the copy.
        let content = Data((0 ..< 2_500_000).map { UInt8(truncatingIfNeeded: $0) })
        let file = try source(content)
        defer { try? FileManager.default.removeItem(at: file) }
        let result = try await client(transport).upload(UploadBody(source: file, name: "Кубик.stl"), folder: 4) { _ in }
        #expect(result == UploadedFile(id: 7, sameAs: 3))
        let request = try #require(await transport.requests.first)
        #expect(request.method == "POST")
        #expect(request.url.absoluteString == "http://printer.local:8000/api/v1/library/files?folder_id=4")
        let type = try #require(request.headers["Content-Type"])
        let boundary = try #require(type.components(separatedBy: "boundary=").last)
        let body = try #require(request.body)
        let end = Data("\r\n--\(boundary)--\r\n".utf8)
        #expect(body.starts(with: Data("--\(boundary)\r\n".utf8)))
        #expect(body.suffix(end.count) == end)
        #expect(body.dropLast(end.count).suffix(content.count) == content)
        #expect(body.range(of: Data(#"name="file"; filename="Кубик.stl""#.utf8)) != nil)
    }

    @Test("The temporary copy does not stay after a success and after an error", arguments: [200, 413])
    func copy(status: Int) async throws {
        let file = try source(Self.zip)
        defer { try? FileManager.default.removeItem(at: file) }
        let body = try UploadBody(source: file, name: "a.3mf")
        #expect(FileManager.default.fileExists(atPath: body.file.path))
        body.remove()
        #expect(!FileManager.default.fileExists(atPath: body.file.path))
        let seen = Seen()
        let transport = Watcher(status: status, seen: seen)
        let address = try #require(ServerAddress("http://printer.local:8000"))
        let client = BambuddyClient(address: address, credential: .none, transport: transport)
        _ = try? await client.upload(UploadBody(source: file, name: "a.3mf"), folder: nil) { _ in }
        let copy = try #require(await seen.file)
        #expect(!FileManager.default.fileExists(atPath: copy.path))
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    private actor Seen {
        var file: URL?

        func set(_ file: URL) {
            self.file = file
        }
    }

    private struct Watcher: BambuddyTransport {
        let status: Int
        let seen: Seen

        func upload(
            _: HTTPRequest, from file: URL, progress _: @escaping @Sendable (Double) -> Void,
        ) async throws -> HTTPResponse {
            #expect(FileManager.default.fileExists(atPath: file.path))
            await seen.set(file)
            return HTTPResponse(status: status, body: Data(#"{"id": 1}"#.utf8))
        }

        func send(_: HTTPRequest) async throws -> HTTPResponse {
            throw APIError.unreachable
        }

        func webSocket(_: URL) -> AsyncThrowingStream<String, any Error> {
            AsyncThrowingStream { $0.finish() }
        }

        func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
            nil
        }
    }

    @Test("The app finds a file that the server refuses", arguments: [
        ("a.3mf", UploadTests.zip, nil), ("A.GCODE.3MF", UploadTests.zip, nil), ("a.stl", Data([1]), nil),
        ("a.step", Data([1]), nil), ("a.gcode", Data([1]), .plainGCode), ("a.3mf", Data([1, 2]), .damaged),
        ("a.zip", UploadTests.zip, .type), ("a", Data([1]), .type), ("a.stl", Data(), .empty),
    ] as [(String, Data, UploadCheck.Problem?)])
    func problems(name: String, head: Data, problem: UploadCheck.Problem?) {
        #expect(UploadCheck.problem(name: name, head: head, size: head.count) == problem)
    }

    @Test("The app corrects a name", arguments: [
        ("Vase 2.3mf", "Vase 2.3mf"), ("a:b/c?.stl", "a_b_c_.stl"), ("Куб.3mf", "Куб.3mf"), ("a.stl. ", "a.stl"),
    ])
    func names(name: String, accepted: String) {
        #expect(UploadCheck.acceptedName(name) == accepted)
    }

    @Test("A long name keeps its ending")
    func longName() {
        let name = UploadCheck.acceptedName(String(repeating: "ж", count: 300) + ".gcode.3mf")
        #expect(name.utf8.count <= 255)
        #expect(name.hasSuffix("ж.gcode.3mf"))
    }
}
