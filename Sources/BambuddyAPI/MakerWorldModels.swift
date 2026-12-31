import Foundation

/// The access of the server to Bambu Cloud. A download from MakerWorld needs it.
public struct CloudAccess: Codable, Equatable, Sendable {
    public var canDownload: Bool
    public var isExpired: Bool

    public init(canDownload: Bool, isExpired: Bool = false) {
        self.canDownload = canDownload
        self.isExpired = isExpired
    }

    public init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        canDownload = source.bool("can_download") ?? source.bool("has_cloud_token") ?? false
        isExpired = source.bool("sign_in_expired") ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case canDownload = "can_download", isExpired = "sign_in_expired"
    }
}

/// The data of a model on MakerWorld. MakerWorld has no official API, so only the number of the model is necessary.
public struct ModelCard: Codable, Equatable, Sendable {
    public var link: ModelLink
    public var name: String?
    public var author: String?
    public var license: String?
    public var image: String?
    public var plates: [ModelPlate]
    /// The files in the library of the server that came from this model.
    public var libraryFiles: [Int]

    /// The profile of the link, else the profile that the author selected, else the first one.
    public var firstChoice: Int? {
        plates.first { $0.id == link.profile }?.id ?? plates.first(where: \.isDefault)?.id ?? plates.first?.id
    }
}

/// A print profile. MakerWorld calls it an instance; one profile has one or more plates.
public struct ModelPlate: Codable, Equatable, Identifiable, Sendable {
    public struct Filament: Codable, Equatable, Sendable {
        public var material: String?
        public var color: String?
        public var grams: Double?
    }

    public var id: Int
    public var name: String?
    public var image: String?
    public var seconds: Int?
    public var grams: Double?
    public var layerHeight: Double?
    public var filaments: [Filament]
    /// The printer of the profile, then the other printers that can print it.
    public var printers: [String]
    public var count: Int
    public var isDefault: Bool
}

struct ResolvedPayload: Decodable {
    let card: ModelCard

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        let design = source.value("design", Design.self)
        card = try ModelCard(
            link: ModelLink(model: source.id("model_id"), profile: source.int("profile_id")),
            name: design?.name, author: design?.author, license: design?.license, image: design?.image,
            plates: source.list("instances", Instance.self).map(\.plate),
            libraryFiles: source.list("already_imported_library_ids", Int.self),
        )
    }

    private struct Named: Decodable {
        let name: String?

        init(from decoder: any Decoder) throws {
            name = try LenientContainer(decoder).string("name")
        }
    }

    private struct Design: Decodable {
        let name, author, license, image: String?

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            name = source.string("title")
            author = source.value("designCreator", Named.self)?.name
            license = source.string("license")
            image = source.string("coverUrl")
        }
    }

    private struct Machine: Decodable {
        let name: String?

        init(from decoder: any Decoder) throws {
            name = try LenientContainer(decoder).string("devProductName")
        }
    }

    private struct Material: Decodable {
        let filament: ModelPlate.Filament

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            filament = ModelPlate.Filament(
                material: source.string("type"), color: source.string("color"), grams: source.double("usedG"),
            )
        }
    }

    private struct Settings: Decodable {
        let layerHeight: Double?

        init(from decoder: any Decoder) throws {
            layerHeight = try LenientContainer(decoder).double("layerHeight")
        }
    }

    private struct Details: Decodable {
        let machines: [Machine]
        let plates: Int
        let layerHeight: Double?

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            machines = [source.value("compatibility", Machine.self)].compactMap(\.self)
                + source.list("otherCompatibility", Machine.self)
            plates = source.list("plates", Anything.self).count
            layerHeight = source.value("projectSettings", Settings.self)?.layerHeight
        }
    }

    private struct Anything: Decodable {}

    private struct Extension: Decodable {
        let details: Details?

        init(from decoder: any Decoder) throws {
            details = try LenientContainer(decoder).value("modelInfo", Details.self)
        }
    }

    private struct Instance: Decodable {
        let plate: ModelPlate

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            // The answer of MakerWorld has this spelling.
            let details = source.value("extention", Extension.self)?.details
            var printers: [String] = []
            for name in (details?.machines ?? []).compactMap(\.name) where !printers.contains(name) {
                printers.append(name)
            }
            plate = try ModelPlate(
                id: source.id("profileId"), name: source.string("title"), image: source.string("cover"),
                seconds: source.int("prediction"), grams: source.double("weight"), layerHeight: details?.layerHeight,
                filaments: source.list("instanceFilaments", Material.self).map(\.filament), printers: printers,
                count: max(details?.plates ?? 1, 1), isDefault: source.bool("isDefault") ?? false,
            )
        }
    }
}

/// A file in the library of the server.
public struct LibraryFile: Codable, Equatable, Sendable {
    public var id: Int
    public var name: String
    /// The library had the file before this import.
    public var wasThere: Bool

    public init(id: Int, name: String, wasThere: Bool = false) {
        self.id = id
        self.name = name
        self.wasThere = wasThere
    }

    /// Only a sliced file can go to the queue.
    public var isSliced: Bool {
        FileName.isSliced(name)
    }

    public init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id("library_file_id")
        name = source.string("filename") ?? source.string("name") ?? "#\(id)"
        wasThere = source.bool("was_existing") ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case id = "library_file_id", name = "filename", wasThere = "was_existing"
    }
}

/// A file that came from MakerWorld.
public struct RecentImport: Codable, Equatable, Identifiable, Sendable {
    public var id: Int
    public var name: String
    public var link: ModelLink?
    public var date: Date?

    public init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id("library_file_id")
        name = FileName.title(source.string("filename") ?? "#\(id)")
        link = source.string("source_url").flatMap { ModelLink(page: $0) }
        date = source.date("created_at")
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(link?.url?.absoluteString, forKey: .link)
        try container.encodeIfPresent(date?.formatted(.iso8601), forKey: .date)
    }

    private enum CodingKeys: String, CodingKey {
        case id = "library_file_id", name = "filename", link = "source_url", date = "created_at"
    }
}

/// A printer, process or filament preset of the slicer on the server.
public struct SlicePreset: Codable, Equatable, Hashable, Sendable {
    public var source: String
    public var id: String
    public var name: String
    /// The names of the printer presets that this preset accepts. nil when the server does not know them.
    public var printers: [String]?

    public init(source: String, id: String, name: String, printers: [String]? = nil) {
        self.source = source
        self.id = id
        self.name = name
        self.printers = printers
    }

    public init(from decoder: any Decoder) throws {
        let container = try LenientContainer(decoder)
        guard let id = container.string("id") else {
            throw DecodingError.valueNotFound(String.self, .init(codingPath: [], debugDescription: "id"))
        }
        self.id = id
        name = container.string("name") ?? id
        source = container.string("source") ?? "standard"
        printers = container.value("compatible_printers", [String].self)
    }

    private enum CodingKeys: String, CodingKey {
        case source, id, name, printers = "compatible_printers"
    }
}

public struct SlicePresets: Codable, Equatable, Sendable {
    public var printer: [SlicePreset]
    public var process: [SlicePreset]
    public var filament: [SlicePreset]
}

struct PresetsPayload: Decodable {
    let presets: SlicePresets

    private struct Tier: Decodable {
        let printer, process, filament: [SlicePreset]

        init(from decoder: any Decoder) throws {
            let source = try LenientContainer(decoder)
            printer = source.list("printer", SlicePreset.self)
            process = source.list("process", SlicePreset.self)
            filament = source.list("filament", SlicePreset.self)
        }
    }

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        // The own presets of the person come first.
        let tiers = ["local", "orca_cloud", "cloud", "standard"].compactMap { source.value($0, Tier.self) }
        presets = SlicePresets(
            printer: tiers.flatMap(\.printer), process: tiers.flatMap(\.process), filament: tiers.flatMap(\.filament),
        )
    }
}

/// What the slicer of the server must do with a file.
public struct SliceOrder: Equatable, Sendable {
    public var printer: SlicePreset
    public var process: SlicePreset
    /// One profile for each filament of the project, in the order of the project.
    public var filaments: [SlicePreset]
    /// The color of each filament. Without it, the slicer writes its own green.
    public var colors: [String?]
    public var plate: Int
    /// The settings of the author stay. The presets are then only a formality of the request.
    public var usesFileSettings: Bool
    /// The values that the person changed. They replace the values of the process profile.
    public var overrides: [String: ProcessValue]

    public init(
        printer: SlicePreset, process: SlicePreset, filaments: [SlicePreset], colors: [String?] = [], plate: Int = 1,
        usesFileSettings: Bool, overrides: [String: ProcessValue] = [:],
    ) {
        self.overrides = overrides
        self.printer = printer
        self.process = process
        self.filaments = filaments
        self.colors = colors
        self.plate = plate
        self.usesFileSettings = usesFileSettings
    }

    struct Body: Encodable {
        struct Reference: Encodable {
            let source, id: String

            init(_ preset: SlicePreset) {
                source = preset.source
                id = preset.id
            }
        }

        enum CodingKeys: String, CodingKey {
            case printer = "printer_preset", process = "process_preset", filaments = "filament_presets"
            case colors = "filament_colours"
            case plate, exportsProject = "export_3mf", usesFileSettings = "use_embedded_settings"
            case overrides = "process_overrides"
        }

        let printer, process: Reference
        let filaments: [Reference]
        let colors: [String]?
        let plate: Int
        // The queue needs the plate picture and the filament data of a project file.
        let exportsProject = true
        let usesFileSettings: Bool
        let overrides: [String: ProcessValue]?
    }

    var body: Body {
        Body(
            printer: .init(printer), process: .init(process),
            filaments: filaments.map(Body.Reference.init),
            colors: colors.contains { $0 != nil } ? colors.map { $0.map { "#" + $0 } ?? "" } : nil, plate: plate,
            usesFileSettings: usesFileSettings,
            // The server ignores the values together with the settings of the file.
            overrides: usesFileSettings || overrides.isEmpty ? nil : overrides,
        )
    }
}

public struct SliceJob: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case waiting, running, completed, failed
    }

    public var id: Int
    public var phase: Phase
    /// The sliced file, after the job.
    public var file: LibraryFile?
    public var reason: String?
    /// The slicer did not accept the profiles, so the server used the settings of the file.
    public var usedFileSettings: Bool

    private struct Outcome: Decodable {
        let usedFileSettings: Bool

        init(from decoder: any Decoder) throws {
            usedFileSettings = try LenientContainer(decoder).bool("used_embedded_settings") ?? false
        }
    }

    public init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        id = try source.id("job_id")
        usedFileSettings = source.value("result", Outcome.self)?.usedFileSettings ?? false
        phase = switch source.string("status") {
        case "completed": .completed
        case "failed", "cancelled": .failed
        case "running": .running
        default: .waiting
        }
        file = source.value("result", LibraryFile.self)
        if var sliced = file, !sliced.isSliced {
            // The server names the result after the print; the file itself is always sliced.
            sliced.name += ".gcode.3mf"
            file = sliced
        }
        reason = source.string("error_detail")
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(phase, forKey: .phase)
        try container.encodeIfPresent(file, forKey: .file)
        try container.encodeIfPresent(reason, forKey: .reason)
        try container.encode(usedFileSettings, forKey: .usedFileSettings)
    }

    private enum CodingKeys: String, CodingKey {
        case id = "job_id", phase = "status", file = "result", reason = "error_detail", usedFileSettings
    }
}

/// The answer of Bambu Cloud to a sign-in through the server.
public enum CloudSignIn: Equatable, Sendable {
    public enum Method: String, Codable, Sendable {
        case email, authenticator
    }

    case done
    /// `ticket` is only for the authenticator.
    case needsCode(Method, ticket: String?)
    case refused(String?)
    /// Bambu refuses the network of the server for some time. No password helps.
    case captcha
}

struct CloudSignInPayload: Decodable {
    let result: CloudSignIn

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        let ticket = source.string("tfa_key")
        result = if source.bool("success") == true {
            .done
        } else if source.string("reason") == "captcha" {
            .captcha
        } else if source.bool("needs_verification") == true {
            .needsCode(source.string("verification_type") == "totp" ? .authenticator : .email, ticket: ticket)
        } else {
            .refused(source.string("message"))
        }
    }
}
