import Foundation

/// A folder of the library. The server sends a tree; the app keeps a list with the parent of each folder.
public struct LibraryFolder: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var parentID: Int?
    public var fileCount: Int
    /// The folder is on an external disk, and the server does not write there.
    public var isReadOnly: Bool
    public var projectID: Int?

    public init(
        id: Int, name: String, parentID: Int? = nil, fileCount: Int = 0, isReadOnly: Bool = false,
        projectID: Int? = nil,
    ) {
        self.projectID = projectID
        self.isReadOnly = isReadOnly
        self.id = id
        self.name = name
        self.parentID = parentID
        self.fileCount = fileCount
    }
}

struct FolderPayload: Decodable {
    /// The folder, then all folders in it.
    let folders: [LibraryFolder]

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        let id = try source.id()
        let folder = LibraryFolder(
            id: id, name: source.string("name") ?? "#\(id)", parentID: source.int("parent_id"),
            fileCount: source.int("file_count") ?? 0,
            isReadOnly: source.bool("is_external") == true && source.bool("external_readonly") == true,
            projectID: source.int("project_id"),
        )
        folders = [folder] + source.list("children", FolderPayload.self).flatMap(\.folders)
    }
}

/// A file in the list of the library.
public struct StoredFile: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var folderID: Int?
    public var filename: String
    /// The name without the ending of the file.
    public var title: String
    public var bytes: Int
    public var date: Date?
    public var seconds: Int?
    public var grams: Double?
    /// The printer model of a sliced file, or of the project of an author.
    public var printerModel: String?
    /// The nozzle that the file is for, in millimeters. Only the answer about one file has it.
    public var nozzle: Double?
    public var printCount: Int
    public var hasImage: Bool
    /// The file is in a folder outside the storage of the server.
    public var isExternal: Bool

    public init(
        id: Int, folderID: Int? = nil, filename: String, bytes: Int = 0, date: Date? = nil, seconds: Int? = nil,
        grams: Double? = nil, printerModel: String? = nil, nozzle: Double? = nil, printCount: Int = 0,
        hasImage: Bool = false, isExternal: Bool = false,
    ) {
        self.id = id
        self.folderID = folderID
        self.filename = filename
        title = FileName.title(filename)
        self.bytes = bytes
        self.date = date
        self.seconds = seconds
        self.grams = grams
        self.printerModel = printerModel
        self.nozzle = nozzle
        self.printCount = printCount
        self.hasImage = hasImage
        self.isExternal = isExternal
    }

    /// Only a sliced file can go to the queue.
    public var isSliced: Bool {
        FileName.isSliced(filename)
    }

    public var canSlice: Bool {
        !isSliced && [".3mf", ".stl", ".step", ".stp"].contains { filename.lowercased().hasSuffix($0) }
    }

    /// The type as a short word, for example "3MF".
    public var kind: String {
        FileName.kind(filename)
    }

    public var file: LibraryFile {
        LibraryFile(id: id, name: filename)
    }
}

public extension StoredFile {
    private struct Metadata: Decodable {
        let nozzle: Double?

        init(from decoder: any Decoder) throws {
            nozzle = try LenientContainer(decoder).double("nozzle_diameter")
        }
    }

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        let id = try source.id()
        self.init(
            id: id,
            folderID: source.int("folder_id"),
            filename: source.string("filename") ?? "#\(id)",
            bytes: source.int("file_size") ?? 0,
            date: source.date("created_at"),
            seconds: source.int("print_time_seconds"),
            grams: source.double("filament_used_grams"),
            printerModel: source.string("sliced_for_model"),
            nozzle: source.value("metadata", Metadata.self)?.nozzle,
            printCount: source.int("print_count") ?? 0,
            hasImage: source.string("thumbnail_path") != nil,
            isExternal: source.bool("is_external") ?? false,
        )
    }
}

public enum FileName {
    public static func isSliced(_ name: String) -> Bool {
        let name = name.lowercased()
        return name.hasSuffix(".gcode") || name.hasSuffix(".gcode.3mf")
    }

    public static func title(_ name: String) -> String {
        for ending in [".gcode.3mf", ".3mf", ".gcode", ".stl", ".step", ".stp"]
            where name.lowercased().hasSuffix(ending) && name.count > ending.count
        {
            return String(name.dropLast(ending.count))
        }
        return name
    }

    public static func kind(_ name: String) -> String {
        if isSliced(name) {
            return "G-code"
        }
        guard let dot = name.lastIndex(of: ".") else { return "?" }
        return name[name.index(after: dot)...].uppercased()
    }
}

/// A printer that exists only on the server. A slicer sends files to it.
public struct VirtualPrinter: Codable, Equatable, Sendable, Identifiable {
    /// What the server does with a file.
    public enum Mode: String, Codable, Sendable, CaseIterable {
        case queue, library, review, proxy, other
    }

    public var id: Int
    public var name: String
    public var model: String?
    public var mode: Mode
    public var isEnabled: Bool
    public var isRunning: Bool
    public var folderID: Int?

    public init(
        id: Int, name: String, model: String? = nil, mode: Mode, isEnabled: Bool = true, isRunning: Bool = true,
        folderID: Int? = nil,
    ) {
        self.id = id
        self.name = name
        self.model = model
        self.mode = mode
        self.isEnabled = isEnabled
        self.isRunning = isRunning
        self.folderID = folderID
    }
}

public extension VirtualPrinter {
    private struct Status: Decodable {
        let isRunning: Bool

        init(from decoder: any Decoder) throws {
            isRunning = try LenientContainer(decoder).bool("running") ?? false
        }
    }

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id()
        name = source.string("name") ?? "#\(id)"
        model = source.string("model_name") ?? source.string("model")
        mode = switch source.string("mode") {
        case "queue", "print_queue": .queue
        // Older servers use the last two names.
        case "library", "immediate", "archive": .library
        case "review": .review
        case "proxy": .proxy
        default: .other
        }
        isEnabled = source.bool("enabled") ?? false
        isRunning = source.value("status", Status.self)?.isRunning ?? false
        folderID = source.int("library_folder_id")
    }
}

struct VirtualPrintersPayload: Decodable {
    let printers: [VirtualPrinter]

    init(from decoder: any Decoder) throws {
        printers = try LenientContainer(decoder).list("printers", VirtualPrinter.self)
    }
}

/// A file from a slicer that waits for a decision.
public struct PendingUpload: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var filename: String
    public var title: String
    public var bytes: Int
    public var date: Date?

    public init(id: Int, filename: String, title: String? = nil, bytes: Int = 0, date: Date? = nil) {
        self.id = id
        self.filename = filename
        self.title = title ?? FileName.title(filename)
        self.bytes = bytes
        self.date = date
    }
}

public extension PendingUpload {
    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        let id = try source.id()
        self.init(
            id: id, filename: source.string("filename") ?? "#\(id)",
            title: source.string("display_name").map(FileName.title),
            bytes: source.int("file_size") ?? 0, date: source.date("uploaded_at"),
        )
    }
}
