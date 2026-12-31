import Foundation

/// The checks of a file before the app sends it as a project.
public enum ProjectFile {
    public enum Problem: String, Codable, Sendable {
        /// Not a ZIP and not a JSON file.
        case type
        /// The file has no project in it.
        case noProject
    }

    /// The names of all files are at the end of a ZIP file.
    private static let zipEnd = 4 << 20
    private static let jsonLimit = 20 << 20

    /// The server makes a project from each JSON object, so the app must look in the file first.
    public static func problem(_ file: URL, name: String) throws -> Problem? {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        switch name.lowercased().split(separator: ".").last {
        case "zip":
            try handle.seek(toOffset: size > UInt64(zipEnd) ? size - UInt64(zipEnd) : 0)
            let end = try handle.readToEnd() ?? Data()
            return end.range(of: Data("project.json".utf8)) == nil ? .noProject : nil
        case "json":
            guard size < UInt64(jsonLimit) else { return .noProject }
            try handle.seek(toOffset: 0)
            let object = try? JSONSerialization.jsonObject(with: handle.readToEnd() ?? Data()) as? [String: Any]
            return object?["name"] is String && object?["bom_items"] is [Any] ? nil : .noProject
        default: return .type
        }
    }
}

private struct FileProgress: Decodable {
    let id: Int
    let done: Int

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id("file_id")
        done = source.int("completed_count") ?? 0
    }
}

private struct FolderOwner: Encodable {
    /// Zero ends the connection.
    let project: Int

    enum CodingKeys: String, CodingKey {
        case project = "project_id"
    }
}

/// The files, the templates and the copies of a project.
public extension BambuddyClient {
    /// The server has the files in the folders of the project.
    func files(ofProject id: Int) async throws -> [StoredFile] {
        try await list("library/files", ["project_id": String(id)])
    }

    /// The number of good prints of each file.
    func printCounts(ofProject id: Int) async throws -> [Int: Int] {
        let list = try await list("projects/\(id)/file-progress", as: FileProgress.self)
        return Dictionary(list.map { ($0.id, $0.done) }) { $1 }
    }

    /// A folder has one project at most. nil removes the folder from its project.
    func connectFolder(_ folder: Int, toProject id: Int?) async throws {
        _ = try await call("PUT", "library/folders/\(folder)", body: FolderOwner(project: id ?? 0))
    }

    func makeTemplate(fromProject id: Int) async throws -> Project {
        try await decode(Project.self, from: call("POST", "projects/\(id)/create-template"))
    }

    func addProject(fromTemplate id: Int) async throws -> Project {
        try await decode(Project.self, from: call("POST", "projects/from-template/\(id)"))
    }

    func setProjectImage(_ id: Int, _ body: UploadBody) async throws {
        _ = try await send(body, to: "projects/\(id)/cover-image")
    }

    func removeProjectImage(_ id: Int) async throws {
        _ = try await call("DELETE", "projects/\(id)/cover-image")
    }

    /// Writes a ZIP file with the models, or a JSON file without them.
    func exportProject(_ id: Int, withFiles: Bool, to file: URL) async throws {
        var request = try request("GET", "projects/\(id)/export", ["format": withFiles ? "zip" : "json"])
        request.isSlow = true
        _ = try await exchange(request) { try await $0.download($1, to: file) }
    }

    /// Each import makes a new project.
    func importProject(_ body: UploadBody) async throws -> Project {
        try await decode(Project.self, from: send(body, to: "projects/import/file"))
    }
}

public extension BambuddyTransport {
    func download(_ request: HTTPRequest, to file: URL) async throws -> HTTPResponse {
        try await download(request, to: file) { _, _ in }
    }

    func download(
        _ request: HTTPRequest, to file: URL, progress: @escaping @Sendable (Int, Int?) -> Void,
    ) async throws -> HTTPResponse {
        let response = try await send(request)
        guard response.status == 200 else { return response }
        progress(response.body.count, response.body.count)
        try response.body.write(to: file)
        return HTTPResponse(status: response.status)
    }
}
