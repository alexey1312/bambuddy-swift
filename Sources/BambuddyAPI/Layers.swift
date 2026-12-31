import Foundation

/// The copy of a G-code while the app reads it.
public enum GCodeFile {
    /// Only the app writes in this folder.
    public static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("LayerbayLayers", isDirectory: true)
    }

    static func new() throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(UUID().uuidString + ".gcode")
    }

    /// Removes each copy, also one that the end of the app interrupted. Call it at the start of the app.
    public static func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }
}

/// A value of the slicer.
public enum ProcessValue: Codable, Equatable, Sendable {
    case one(String)
    /// One value for each kind of nozzle.
    case list([String])

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let list = try? container.decode([String].self) {
            self = .list(list)
        } else {
            self = try .one(container.decode(String.self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .one(text): try container.encode(text)
        case let .list(list): try container.encode(list)
        }
    }
}

/// The values of a process profile, with the names of the slicer.
public struct ProcessValues: Codable, Equatable, Sendable {
    public var values: [String: ProcessValue]

    public init(_ values: [String: ProcessValue]) {
        self.values = values
    }

    /// A value of a form that the app does not know must not hide the others.
    struct Lenient: Decodable {
        let value: ProcessValue?

        init(from decoder: any Decoder) throws {
            value = try? ProcessValue(from: decoder)
        }
    }

    struct Payload: Decodable {
        let values: ProcessValues?

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            let all = (source.value("values", [String: Lenient].self) ?? [:]).compactMapValues(\.value)
            values = source.bool("resolved") == false || all.isEmpty ? nil : ProcessValues(all)
        }
    }
}

/// The plates of a project, and the settings that its author changed.
public struct ProjectFacts: Equatable, Sendable {
    public var plates: [PrintPlate]
    public var changes: ProcessValues

    public init(plates: [PrintPlate] = [], changes: ProcessValues = ProcessValues([:])) {
        self.plates = plates
        self.changes = changes
    }

    struct Payload: Decodable {
        private struct Change: Decodable {
            let key: String
            let value: ProcessValue?

            init(from decoder: any Decoder) throws {
                let source = try LenientContainer(decoder)
                key = source.string("key") ?? ""
                value = source.value("value", ProcessValue.self)
            }
        }

        let facts: ProjectFacts

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            let changes = source.list("design_overrides", Change.self).compactMap { change in
                change.value.map { (change.key, $0) }
            }
            facts = ProjectFacts(
                plates: source.list("plates", PrintPlate.self),
                changes: ProcessValues(Dictionary(changes) { $1 }),
            )
        }
    }
}

public extension BambuddyClient {
    /// Downloads the G-code of one plate and gives it to `read`. The copy on the disk goes away in each case.
    /// `plate` is nil for a file with one plate.
    func gcode<Value: Sendable>(
        of source: PrintSource, plate: Int?, progress: @escaping @Sendable (Int, Int?) -> Void,
        read: @Sendable (URL) async throws -> Value,
    ) async throws -> Value {
        let file = try GCodeFile.new()
        defer { try? FileManager.default.removeItem(at: file) }
        var request = try request("GET", source.path + "/gcode", plate.map { ["plate": String($0)] } ?? [:])
        request.isSlow = true
        _ = try await exchange(request) { try await $0.download($1, to: file, progress: progress) }
        try Task.checkCancellation()
        return try await read(file)
    }

    /// nil when the server does not know the values of the profile.
    func processValues(_ preset: SlicePreset) async throws -> ProcessValues? {
        try await decode(
            ProcessValues.Payload.self,
            from: call("GET", "slicer/preset-values", ["source": preset.source, "id": preset.id]),
        ).values
    }

    func project(_ source: PrintSource) async throws -> ProjectFacts {
        try await get(source.path + "/plates", as: ProjectFacts.Payload.self).facts
    }
}
