import BambuddyAPI
import Foundation

/// The upload of the demo server.
struct DemoUpload: Sendable {
    /// The server saves the next file, but its answer does not come.
    var losesAnswer = false
    /// The connection ends in the middle of the next file.
    var breaks = false
    var limit = Int.max
    /// The first bytes and the size of each file that a person sent.
    var contents: [Int: Content] = [:]

    struct Content: Equatable {
        var head: Data
        var size: Int
    }

    /// The name and the content from the body of a form with one file.
    static func read(_ file: URL) throws -> (name: String, content: Content)? {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let size = try Int(handle.seekToEnd())
        try handle.seek(toOffset: 0)
        let start = try handle.read(upToCount: 4096) ?? Data()
        guard let end = start.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let lines = String(decoding: start[..<end.lowerBound], as: UTF8.self)
        guard let mark = lines.range(of: "filename=\""), let boundary = lines.components(separatedBy: "\r\n").first,
              let quote = lines[mark.upperBound...].firstIndex(of: "\"")
        else { return nil }
        let bytes = size - start.distance(from: start.startIndex, to: end.upperBound) - boundary.utf8.count - 6
        return (
            String(lines[mark.upperBound ..< quote]),
            Content(head: Data(start[end.upperBound...].prefix(min(bytes, 512))), size: bytes),
        )
    }
}

public extension DemoServer {
    /// The folder is on an external disk without write access.
    func setReadOnly(folder: Int) {
        maker.readOnly.insert(folder)
    }

    /// The file comes to the library, but the app gets no answer.
    func loseNextUploadAnswer() {
        upload.losesAnswer = true
    }

    func breakNextUpload() {
        upload.breaks = true
    }

    func limitUploads(to bytes: Int) {
        upload.limit = bytes
    }

    func upload(
        _ request: HTTPRequest, from file: URL, progress: @escaping @Sendable (Double) -> Void,
    ) async throws -> HTTPResponse {
        guard let (name, content) = try DemoUpload.read(file) else { return Self.error(400, "Incorrect form") }
        for step in 1 ... 10 {
            try await sleep(0.2)
            if step > 5, upload.breaks {
                upload.breaks = false
                throw URLError(.networkConnectionLost)
            }
            progress(Double(step) / 10)
        }
        incoming = (name, content)
        defer { incoming = nil }
        let answer = try await send(request)
        if upload.losesAnswer {
            upload.losesAnswer = false
            throw URLError(.networkConnectionLost)
        }
        return answer
    }

    internal func receiveFile(_ entry: Entry) -> HTTPResponse {
        guard let incoming else { return Self.error(422, "The request has no file") }
        guard incoming.content.size <= upload.limit else {
            return HTTPResponse(status: 413, body: Data("<html></html>".utf8))
        }
        let folder = entry.query["folder_id"].flatMap(Int.init)
        let same = upload.contents.first { $0.value == incoming.content }?.key
        let file = addFile(incoming.name, DemoContent.gear, link: nil, folder: folder, bytes: incoming.content.size)
        upload.contents[file.id] = incoming.content
        return Self.json(["id": file.id, "filename": file.name, "duplicate_of": same ?? NSNull()])
    }
}
