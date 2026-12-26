import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The checks before an upload. The server refuses the same files, but only after it has all their bytes.
public enum UploadCheck {
    public enum Problem: Equatable, Sendable {
        /// The library takes 3MF, STL and STEP files from the app.
        case type
        /// The printer needs a sliced 3MF file and not the plain G-code.
        case plainGCode
        /// A 3MF file is a ZIP file, and this one is not.
        case damaged
        case empty
    }

    static let endings = [".3mf", ".stl", ".step", ".stp"]
    static let nameLimit = 255

    /// `head` has the first bytes of the file.
    public static func problem(name: String, head: Data, size: Int) -> Problem? {
        let name = name.lowercased()
        if name.hasSuffix(".gcode") {
            return .plainGCode
        }
        guard endings.contains(where: name.hasSuffix) else { return .type }
        guard size > 0 else { return .empty }
        return name.hasSuffix(".3mf") && !head.starts(with: [0x50, 0x4B, 0x03, 0x04]) ? .damaged : nil
    }

    /// The name that the server accepts. It is the same name when nothing is incorrect.
    public static func acceptedName(_ name: String) -> String {
        let forbidden: Set<Character> = ["<", ">", ":", "\"", "/", "\\", "|", "?", "*"]
        var result = String(name.map { character in
            let isControl = character.unicodeScalars.contains { $0.value < 32 || $0.value == 127 }
            return isControl || forbidden.contains(character) ? "_" : character
        })
        while let last = result.last, last == " " || last == "." {
            result.removeLast()
        }
        guard result.utf8.count > nameLimit else { return result }
        let ending = ([".gcode.3mf"] + endings).first { result.lowercased().hasSuffix($0) } ?? ""
        var title = result.dropLast(ending.count)
        let end = result.suffix(ending.count)
        while title.utf8.count + end.utf8.count > nameLimit {
            title.removeLast()
        }
        return String(title + end)
    }
}

/// The body of an upload as a temporary file. A large model does not fit in the memory of a phone.
public struct UploadBody: Sendable {
    public let file: URL
    let boundary: String

    /// Only the app writes in this folder.
    public static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("LayerbayUpload", isDirectory: true)
    }

    /// Removes each copy, also one from an upload that the end of the app interrupted. Call it at the start of the app.
    public static func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }

    public init(source: URL, name: String) throws {
        boundary = "layerbay-" + UUID().uuidString
        file = Self.folder.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        guard FileManager.default.createFile(atPath: file.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        do {
            let input = try FileHandle(forReadingFrom: source)
            defer { try? input.close() }
            let output = try FileHandle(forWritingTo: file)
            defer { try? output.close() }
            let head = "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\n"
                + "Content-Type: application/octet-stream\r\n\r\n"
            try output.write(contentsOf: Data(head.utf8))
            while try Self.copyPart(input, output) {
                try Task.checkCancellation()
            }
            try output.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
        } catch {
            remove()
            throw error
        }
    }

    public func remove() {
        try? FileManager.default.removeItem(at: file)
    }

    private static func copyPart(_ input: FileHandle, _ output: FileHandle) throws -> Bool {
        func step() throws -> Bool {
            guard let part = try input.read(upToCount: 1 << 20), !part.isEmpty else { return false }
            try output.write(contentsOf: part)
            return true
        }
        #if canImport(ObjectiveC)
            // Without a pool, all parts stay in the memory until the end.
            return try autoreleasepool(invoking: step)
        #else
            return try step()
        #endif
    }
}

/// The answer to an upload.
public struct UploadedFile: Equatable, Sendable, Decodable {
    public var id: Int
    /// A file of the library with the same content.
    public var sameAs: Int?

    public init(id: Int, sameAs: Int? = nil) {
        self.id = id
        self.sameAs = sameAs
    }

    public init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id()
        sameAs = source.int("duplicate_of")
    }
}

public extension BambuddyClient {
    /// Sends one file to a folder of the library; nil is the start of the library.
    /// `progress` gets values from 0 to 1. The function removes its temporary copy in each case.
    func upload(
        _ body: UploadBody, folder: Int?, progress: @escaping @Sendable (Double) -> Void,
    ) async throws -> UploadedFile {
        let query = folder.map { ["folder_id": String($0)] } ?? [:]
        return try await decode(UploadedFile.self, from: send(body, to: "library/files", query, progress: progress))
    }

    internal func send(
        _ body: UploadBody, to path: String, _ query: [String: String] = [:],
        progress: @escaping @Sendable (Double) -> Void = { _ in },
    ) async throws -> Data {
        defer { body.remove() }
        var request = try request("POST", path, query)
        request.headers["Content-Type"] = "multipart/form-data; boundary=\(body.boundary)"
        return try await exchange(request) { try await $0.upload($1, from: body.file, progress: progress) }.body
    }
}

public extension URLSessionTransport {
    func upload(
        _ request: HTTPRequest, from file: URL, progress: @escaping @Sendable (Double) -> Void,
    ) async throws -> HTTPResponse {
        let work = UploadWork()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = slow.uploadTask(with: URLRequest(request), fromFile: file) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let http = response as? HTTPURLResponse {
                        continuation.resume(returning: HTTPResponse(status: http.statusCode, body: data ?? Data()))
                    } else {
                        continuation.resume(throwing: APIError.badAnswer)
                    }
                }
                work.start(task, progress)
            }
        } onCancel: {
            work.cancel()
        }
    }
}

/// A task that a different thread can cancel, also before its start. It reads the progress some times in a second:
/// this works in the same way in both versions of Foundation.
private final class UploadWork: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionTask?
    private var isCancelled = false

    func start(_ task: URLSessionTask, _ progress: @escaping @Sendable (Double) -> Void) {
        let stops = lock.withLock {
            self.task = task
            return isCancelled
        }
        task.resume()
        if stops {
            task.cancel()
        }
        Task { [weak self] in
            while let task = self?.running {
                let total = task.countOfBytesExpectedToSend
                if total > 0 {
                    progress(min(1, Double(task.countOfBytesSent) / Double(total)))
                }
                try await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    func cancel() {
        lock.withLock {
            isCancelled = true
            return task
        }?.cancel()
    }

    private var running: URLSessionTask? {
        lock.withLock { task.flatMap { $0.state == .completed ? nil : $0 } }
    }
}
