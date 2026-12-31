import BambuddyAPI
import Foundation

public enum ImportAction: Sendable {
    case setLink(String)
    case resolve
    case selectPlate(Int)
    case save
    case openInBrowser
    case dismissError
    case loadRecent
    case close

    case setEmail(String)
    case setPassword(String)
    case setCode(String)
    case signIn
    case cancelSignIn

    case slice
    case selectPreset(ImportState.PresetKind, String)
    /// The plate of a project that the slicer reads.
    case selectSlicePlate(Int)
    /// The profile for one color of the plate.
    case selectFilament(color: Int, id: String)
    case setFileSettings(Bool)
    case setSetting(SliceSetting, Double)
    case setSupports(SliceSettings.Supports)
    case setOnlyFromPlate(Bool)
    /// Goes back to the value of the profile.
    case resetSetting(SliceSetting)
    case confirmSlice
    case cancelSlice
    case addToQueue
    /// Closes the card and opens the sliced file in the library.
    case showInLibrary
    case openLayers
    case openInStudio
}

public enum ImportMessage: Sendable {
    /// Opens the card of a model. nil opens the link field.
    case open(ModelLink?)
    /// A text from the share sheet of the system.
    case openText(String)
    /// Opens the step after an import for a file of the library.
    case openFile(LibraryFile)
    case loadRecent
    case printers([Printer])
    case recent(Result<[RecentImport], APIError>)
    case card(Result<ModelCard, APIError>)
    case access(CloudAccess?)
    case saved(Result<LibraryFile, APIError>)
    case slicer(Bool)
    case signedIn(Result<CloudSignIn, APIError>)
    /// The profiles of the server, and the details of the file that the slicer reads.
    case presets(Result<SlicePresets, APIError>, StoredFile?)
    case slicePlates([PrintPlate], changes: ProcessValues? = nil)
    /// nil when the server does not know the values of the profile.
    case processValues(ProcessValues?)
    /// nil when the server did not give the colors.
    case sliceColors([PlateFilament]?)
    /// The job of a file of the library. The last answer also has the details of the sliced file.
    case job(file: Int, Result<SliceJob, APIError>, StoredFile?)
    /// The print is in the queue.
    case queued
    case studio(Result<URL, APIError>)
}

/// The sign-in to Bambu Cloud on the server. The coding keys keep the secrets out of each output.
public struct CloudForm: Codable, Equatable, Sendable {
    public enum Reason: String, Codable, Sendable {
        case missing, expired
    }

    public var reason: Reason
    public var email = ""
    public var password = ""
    public var code = ""
    /// The server waits for this code.
    public var method: CloudSignIn.Method?
    public var isBusy = false
    public var error: UserError?
    var ticket: String?

    public init(reason: Reason) {
        self.reason = reason
    }

    public var canContinue: Bool {
        !isBusy && (method == nil ? !email.isEmpty && !password.isEmpty : !code.isEmpty)
    }

    private enum CodingKeys: String, CodingKey {
        case reason, email, method, isBusy, error
    }
}

public struct SliceForm: Codable, Equatable, Sendable {
    /// nil while the server sends the list.
    public var presets: SlicePresets?
    public var printer: SlicePreset?
    public var process: SlicePreset?
    /// The plates of the project. The person selects one when there are more.
    public var plates: [PrintPlate] = []
    public var plate = 1
    /// All filaments of the project in their order. A file without this data has one.
    public var colors = [PlateFilament(id: 1)]
    /// The server can need some time for the colors.
    public var isReadingColors = true
    /// The profile for each color.
    public var filaments: [Int: SlicePreset] = [:]
    /// The settings of the author. The server then ignores the selected profiles.
    public var usesFileSettings = false
    /// The printer model that the file is for; nil when nobody knows it.
    public var fileModel: String?
    /// The nozzle that the file is for, in millimeters.
    public var fileNozzle: Double?
    /// Only a project file has settings.
    public var hasFileSettings = true
    /// The values of the selected process.
    public var processValues: ProcessValues?
    public var isReadingValues = false
    /// The settings that the author of the file changed.
    public var fileValues: ProcessValues?
    /// The changes of the person. nil is a setting without a change.
    public var settings = SliceSettings()

    public init(hasFileSettings: Bool = true) {
        self.hasFileSettings = hasFileSettings
    }

    /// The colors that the plate uses.
    public var usedColors: [PlateFilament] {
        colors.filter(\.isUsed)
    }

    /// The presets for the selected printer. A preset that names no printer stays in the list.
    public func options(_ kind: ImportState.PresetKind) -> [SlicePreset] {
        guard let presets else { return [] }
        if kind == .printer {
            return presets.printer
        }
        let all = kind == .process ? presets.process : presets.filament
        guard let printer else { return all }
        return all.filter { $0.printers?.contains(printer.name) ?? true }
    }

    /// The selected printer and its nozzle are those of the file. nil when one of them is not known.
    public var fitsFile: Bool? {
        guard let printer, let fileModel else { return nil }
        guard ImportState.isPreset(printer.name, for: fileModel) else {
            // The name of an own profile can say nothing about the printer.
            return printer.name.hasPrefix("Bambu Lab") ? false : nil
        }
        return fileNozzle.map { ImportState.isPreset(printer.name, for: fileModel, nozzle: "\($0)nozzle") }
    }

    /// The settings of a file for a different printer make a file that the selected printer cannot print.
    public var permitsFileSettings: Bool {
        hasFileSettings && fitsFile != false
    }

    public var canSlice: Bool {
        printer != nil && process != nil && !isReadingColors && colors.allSatisfy { filaments[$0.id] != nil }
    }
}

extension SliceForm {
    /// The card of MakerWorld knows the colors when the server does not.
    mutating func setColors(_ read: [PlateFilament], _ card: ModelPlate?) {
        let known = (card?.filaments ?? []).enumerated().map {
            PlateFilament(id: $0 + 1, material: $1.material, color: $1.color)
        }
        colors = [read, known, colors].first { !$0.isEmpty } ?? colors
        fillFilaments(card)
    }

    /// Selects a profile with the material of each color.
    mutating func fillFilaments(_ card: ModelPlate?) {
        let options = options(.filament)
        filaments = [:]
        for color in colors {
            let material = color.material ?? card?.filaments.first?.material
            let fitting = material.flatMap { text in
                options.first { $0.name.localizedCaseInsensitiveContains(text) }
            }
            // A profile for a different material can spoil the print, so the person selects it.
            filaments[color.id] = material == nil ? options.first : fitting
        }
    }

    /// The first preset with this text in its name, else the first one.
    static func choose(_ presets: [SlicePreset], _ text: String?) -> SlicePreset? {
        text.flatMap { text in presets.first { $0.name.localizedCaseInsensitiveContains(text) } } ?? presets.first
    }
}

/// A slice that the server did not end yet.
public struct SliceWork: Codable, Equatable, Sendable {
    public var file: LibraryFile
    public var model: String?
    /// The person selected the profiles, not the settings of the file.
    var asksForProfiles = false
    /// nil until the server accepts the order.
    public var job: SliceJob?
}

/// The end of a slice.
public struct SliceResult: Codable, Equatable, Sendable, Identifiable {
    /// The number of the source.
    public var id: Int
    public var title: String
    public var sliced: LibraryFile?
    public var seconds: Int?
    public var grams: Double?
    /// The server used the settings of the file, against the selection of the person.
    public var hasIgnoredProfiles = false
    public var error: UserError?

    init(_ work: SliceWork, _ result: Result<SliceJob, APIError>, _ details: StoredFile?) {
        id = work.file.id
        title = FileName.title(work.file.name)
        switch result {
        // The server forgets a job after some time and after a restart.
        case .failure(.rejected(404, _)) where work.job != nil: error = UserError(.lostSlice)
        case let .failure(problem): error = UserError(problem)
        case let .success(job) where job.phase == .completed:
            sliced = job.file
            error = job.file == nil ? UserError(.badAnswer) : nil
            seconds = details?.seconds
            grams = details?.grams
            hasIgnoredProfiles = work.asksForProfiles && job.usedFileSettings
        case let .success(job): error = UserError(.slicing, reason: job.reason)
        }
    }
}

public struct ImportState: Codable, Equatable, Sendable {
    public enum Step: String, Codable, Sendable {
        case link, card, saved
    }

    public enum PresetKind: String, Codable, Sendable, CaseIterable {
        case printer, process, filament
    }

    public var isOpen = false
    /// Counts the actions of the user that succeeded. The device answers each one with a tap.
    public var successes = 0
    public var step = Step.link
    public var text = ""
    public var link: ModelLink?
    public var card: ModelCard?
    public var plate: Int?
    public var access: CloudAccess?
    public var isBusy = false
    public var error: UserError?
    public var signIn: CloudForm?

    public var file: LibraryFile?
    /// nil until the server answers.
    public var hasSlicer: Bool?
    public var slice: SliceForm?
    public var job: SliceJob?
    /// The printer model of the last slice.
    var slicedModel: String?
    /// The server used the settings of the file, against the selection of the person.
    public var hasIgnoredProfiles = false
    /// The sliced file that can go to the queue.
    public var sliced: LibraryFile?
    /// The print time and the weight of the sliced file.
    public var seconds: Int?
    public var grams: Double?
    public var isInQueue = false
    /// The slices on the server, by the number of the source. They continue when the card closes.
    public var works: [Int: SliceWork] = [:]

    public var recent: [RecentImport] = []
    public var hasLoadedRecent = false
    /// The server address has no encryption. The password of Bambu Cloud goes through it.
    public var isExposed: Bool
    /// The share extension stops after the import: the system can end it at any time.
    public var stopsWhenSaved: Bool
    var printerModels: [String] = []
    /// The file was in the library before: the card does not speak about an import.
    public var isFromLibrary = false

    public init(isExposed: Bool = false, stopsWhenSaved: Bool = false) {
        self.isExposed = isExposed
        self.stopsWhenSaved = stopsWhenSaved
        isOpen = stopsWhenSaved
    }

    public var selectedPlate: ModelPlate? {
        card?.plates.first { $0.id == plate }
    }

    public var isSlicing: Bool {
        job.map { $0.phase == .waiting || $0.phase == .running } ?? false
    }

    /// One of the printers of the person can print this profile. nil when the answer names no printer.
    public func fits(_ plate: ModelPlate) -> Bool? {
        guard !plate.printers.isEmpty, !printerModels.isEmpty else { return nil }
        let models = Set(printerModels.map(Self.modelKey))
        return plate.printers.contains { models.contains(Self.modelKey($0)) }
    }

    /// "Bambu Lab A1 0.4 nozzle" is for "A1" and not for "A1 mini".
    static func isPreset(_ name: String, for model: String, nozzle: String = "0.") -> Bool {
        let name = modelKey(name).replacingOccurrences(of: "x1carbon", with: "x1c")
        return name.hasPrefix(modelKey(model) + nozzle)
    }

    /// Bambuddy writes "X1C" and MakerWorld writes "X1 Carbon".
    static func modelKey(_ name: String) -> String {
        let key = name.lowercased().filter { !$0.isWhitespace && $0 != "-" }
            .replacingOccurrences(of: "bambulab", with: "")
        return key == "x1carbon" ? "x1c" : key
    }
}
