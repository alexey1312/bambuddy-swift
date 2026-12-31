import BambuddyAPI
import Foundation

/// One setting before a slice.
public enum SliceSetting: String, Codable, Sendable, CaseIterable, Identifiable {
    case layerHeight, walls, infill, supports, speed

    public var id: String {
        rawValue
    }
}

/// The settings that a person changes most often. nil is a value that nobody knows, or that nobody changed.
public struct SliceSettings: Codable, Equatable, Sendable {
    public enum Supports: String, Codable, Sendable, CaseIterable {
        case none, tree, normal
    }

    /// In mm.
    public var layerHeight: Double?
    public var walls: Int?
    /// In percent.
    public var infill: Int?
    public var supports: Supports?
    public var onlyFromPlate: Bool?
    /// In percent of the speed in the profile.
    public var speed: Int?

    public init(
        layerHeight: Double? = nil, walls: Int? = nil, infill: Int? = nil, supports: Supports? = nil,
        onlyFromPlate: Bool? = nil, speed: Int? = nil,
    ) {
        self.layerHeight = layerHeight
        self.walls = walls
        self.infill = infill
        self.supports = supports
        self.onlyFromPlate = onlyFromPlate
        self.speed = speed
    }

    /// The first layer, bridges and overhangs are not in the list: a different speed can spoil them.
    static let speedKeys = [
        "outer_wall_speed", "inner_wall_speed", "sparse_infill_speed", "internal_solid_infill_speed",
        "top_surface_speed", "gap_infill_speed", "support_speed", "support_interface_speed",
    ]

    /// The slicer refuses a full infill with each other pattern.
    static let fullPatterns: Set<String> = [
        "zig-zag", "rectilinear", "alignedrectilinear", "monotonic", "monotonicline", "concentric", "hilbertcurve",
        "archimedeanchords", "octagramspiral",
    ]
    static let fullPattern = "zig-zag"
}

extension SliceSettings {
    /// The values of a profile, or of the settings in a file.
    init(_ values: ProcessValues) {
        self.init(
            layerHeight: values.number("layer_height"),
            walls: values.number("wall_loops").map { Int($0) },
            infill: values.percent("sparse_infill_density"),
            supports: values.first("enable_support").map { isOn in
                guard isOn == "1" else { return .none }
                return values.first("support_type")?.hasPrefix("normal") == true ? .normal : .tree
            },
            onlyFromPlate: values.first("support_on_build_plate_only").map { $0 == "1" },
            speed: Self.speedKeys.contains { values.speeds($0) != nil } ? 100 : nil,
        )
    }

    /// The values of `self`, and the values of `other` for the settings without one.
    func filled(from other: SliceSettings) -> SliceSettings {
        SliceSettings(
            layerHeight: layerHeight ?? other.layerHeight, walls: walls ?? other.walls, infill: infill ?? other.infill,
            supports: supports ?? other.supports, onlyFromPlate: onlyFromPlate ?? other.onlyFromPlate,
            speed: speed ?? other.speed,
        )
    }

    /// The values that are different from `base`.
    func changes(from base: SliceSettings) -> SliceSettings {
        func changed<Value: Equatable>(_ path: KeyPath<SliceSettings, Value?>) -> Value? {
            self[keyPath: path] == base[keyPath: path] ? nil : self[keyPath: path]
        }
        return SliceSettings(
            layerHeight: changed(\.layerHeight), walls: changed(\.walls), infill: changed(\.infill),
            supports: changed(\.supports), onlyFromPlate: changed(\.onlyFromPlate), speed: changed(\.speed),
        )
    }

    /// The names and values of the slicer. `values` is the profile that they change.
    func overrides(_ values: ProcessValues?) -> [String: ProcessValue] {
        var result: [String: ProcessValue] = [:]
        if let layerHeight {
            result["layer_height"] = .one(Self.text(layerHeight))
        }
        if let walls {
            result["wall_loops"] = .one(String(walls))
        }
        if let infill {
            result["sparse_infill_density"] = .one("\(infill)%")
            if infill == 100, !Self.fullPatterns.contains(values?.first("sparse_infill_pattern") ?? "") {
                result["sparse_infill_pattern"] = .one(Self.fullPattern)
            }
        }
        if let supports {
            result["enable_support"] = .one(supports == .none ? "0" : "1")
            result["support_type"] = switch supports {
            case .none: nil
            case .tree: .one("tree(auto)")
            case .normal: .one("normal(auto)")
            }
        }
        if let onlyFromPlate {
            result["support_on_build_plate_only"] = .one(onlyFromPlate ? "1" : "0")
        }
        if let speed, let values {
            for key in Self.speedKeys {
                guard let speeds = values.speeds(key) else { continue }
                let next = speeds.map { Self.text(($0 * Double(speed) / 100).rounded()) }
                // The slicer wants the form that the profile has.
                if case .list = values.values[key] {
                    result[key] = .list(next)
                } else {
                    result[key] = next.first.map(ProcessValue.one)
                }
            }
        }
        return result
    }

    /// A number for the slicer: a point and two digits at most.
    private static func text(_ number: Double) -> String {
        let hundredths = Int((number * 100).rounded())
        let (whole, rest) = hundredths.quotientAndRemainder(dividingBy: 100)
        guard rest != 0 else { return String(whole) }
        return rest % 10 == 0 ? "\(whole).\(rest / 10)" : "\(whole).\(rest < 10 ? "0" : "")\(rest)"
    }
}

extension ProcessValues {
    func first(_ key: String) -> String? {
        switch values[key] {
        case let .one(text): text
        case let .list(list): list.first
        case nil: nil
        }
    }

    func number(_ key: String) -> Double? {
        first(key).flatMap(Double.init)
    }

    func percent(_ key: String) -> Int? {
        first(key).flatMap { Double($0.replacingOccurrences(of: "%", with: "")) }.map { Int($0.rounded()) }
    }

    /// nil when one value is not a number: a percent value already follows a different speed.
    func speeds(_ key: String) -> [Double]? {
        let list: [String] = switch values[key] {
        case let .one(text): [text]
        case let .list(list): list
        case nil: []
        }
        let numbers = list.compactMap(Double.init)
        return numbers.isEmpty || numbers.count != list.count ? nil : numbers
    }
}

// MARK: The form

public extension SliceForm {
    /// The values without a change of the person. The server keeps the supports of a project file.
    var baseSettings: SliceSettings {
        let profile = processValues.map(SliceSettings.init) ?? SliceSettings()
        guard let file = fileValues.map(SliceSettings.init), let supports = file.supports, supports != .none else {
            return profile
        }
        return SliceSettings(supports: supports).filled(from: profile)
    }

    /// The values that the slice will use, as far as the app knows them.
    var shownSettings: SliceSettings {
        settings.filled(from: baseSettings)
    }

    /// The app does not know the values of the author, and the server ignores each change.
    var canChangeSettings: Bool {
        !usesFileSettings
    }

    func isChanged(_ setting: SliceSetting) -> Bool {
        switch setting {
        case .layerHeight: settings.layerHeight != nil
        case .walls: settings.walls != nil
        case .infill: settings.infill != nil
        case .supports: settings.supports != nil || settings.onlyFromPlate != nil
        case .speed: settings.speed != nil
        }
    }

    /// Without a value of the profile, there is no speed to multiply.
    func isAvailable(_ setting: SliceSetting) -> Bool {
        setting != .speed || baseSettings.speed != nil
    }

    /// The limits and the step of a number. nil for the supports.
    func scale(_ setting: SliceSetting) -> (range: ClosedRange<Double>, step: Double)? {
        switch setting {
        case .layerHeight:
            // A layer can have from one fifth to seven tenths of the nozzle.
            let nozzle = nozzle
            let own = baseSettings.layerHeight ?? nozzle / 2
            return (min(nozzle * 0.2, own) ... max(nozzle * 0.7, own), nozzle / 10)
        case .walls: return (1 ... 10, 1)
        case .infill: return (0 ... 100, 5)
        case .speed: return (50 ... 150, 5)
        case .supports: return nil
        }
    }

    func value(_ setting: SliceSetting, of settings: SliceSettings) -> Double? {
        switch setting {
        case .layerHeight: settings.layerHeight
        case .walls: settings.walls.map(Double.init)
        case .infill: settings.infill.map(Double.init)
        case .speed: settings.speed.map(Double.init)
        case .supports: nil
        }
    }

    /// The value one step up (1) or down (-1). nil at the limit.
    func next(_ setting: SliceSetting, _ steps: Int) -> Double? {
        guard let (range, step) = scale(setting) else { return nil }
        guard let current = value(setting, of: shownSettings) else {
            return switch setting {
            // The first tap starts with a usual value.
            case .layerHeight: nozzle / 2
            case .walls: 2
            case .infill: 15
            case .speed, .supports: nil
            }
        }
        let next = min(max(current + Double(steps) * step, range.lowerBound), range.upperBound)
        return abs(next - current) < 0.001 ? nil : next
    }

    /// "Bambu Lab A1 0.4 nozzle" has a nozzle of 0.4 mm.
    internal var nozzle: Double {
        let words = printer?.name.split(separator: " ") ?? []
        return words.compactMap { Double($0) }.last { (0.1 ... 1.2).contains($0) } ?? 0.4
    }

    internal var overrides: [String: ProcessValue] {
        usesFileSettings ? [:] : settings.overrides(processValues)
    }
}

extension SliceForm {
    mutating func set(_ setting: SliceSetting, _ value: Double) {
        guard canChangeSettings, isAvailable(setting), let range = scale(setting)?.range, value.isFinite else { return }
        let value = min(max(value, range.lowerBound), range.upperBound)
        var next = shownSettings
        switch setting {
        case .layerHeight: next.layerHeight = (value * 100).rounded() / 100
        case .walls: next.walls = Int(value.rounded())
        case .infill: next.infill = Int(value.rounded())
        case .speed: next.speed = Int(value.rounded())
        case .supports: return
        }
        settings = next.changes(from: baseSettings)
    }

    mutating func set(_ supports: SliceSettings.Supports) {
        guard canChangeSettings else { return }
        var next = shownSettings
        next.supports = supports
        settings = next.changes(from: baseSettings)
        if supports == .none {
            settings.onlyFromPlate = nil
        }
    }

    mutating func set(onlyFromPlate isOn: Bool) {
        guard canChangeSettings, shownSettings.supports.map({ $0 != .none }) == true else { return }
        var next = shownSettings
        next.onlyFromPlate = isOn
        settings = next.changes(from: baseSettings)
    }

    mutating func reset(_ setting: SliceSetting) {
        guard canChangeSettings else { return }
        switch setting {
        case .layerHeight: settings.layerHeight = nil
        case .walls: settings.walls = nil
        case .infill: settings.infill = nil
        case .speed: settings.speed = nil
        case .supports:
            settings.supports = nil
            settings.onlyFromPlate = nil
        }
    }
}

extension SliceForm {
    mutating func change(_ action: ImportAction) {
        switch action {
        case let .setFileSettings(isOn): usesFileSettings = permitsFileSettings && isOn
        case let .setSetting(setting, value): set(setting, value)
        case let .setSupports(supports): set(supports)
        case let .setOnlyFromPlate(isOn): set(onlyFromPlate: isOn)
        case let .resetSetting(setting): reset(setting)
        default: break
        }
    }

    mutating func finishReading(_ values: ProcessValues?) {
        isReadingValues = false
        processValues = values
        // A person can change a setting before the answer.
        settings = settings.changes(from: baseSettings)
    }

    /// Keeps the profiles and the facts of the file, and gives the first choice of a printer.
    mutating func start(
        _ presets: SlicePresets, _ details: StoredFile?, _ plate: ModelPlate?, own: [String],
    ) -> SlicePreset? {
        self.presets = presets
        // The settings in a file are for the first printer of its profile. The others can only print it.
        let models = [details?.printerModel].compactMap(\.self) + (plate?.printers ?? [])
        fileModel = models.first
        fileNozzle = details?.nozzle
        let ownKeys = Set(own.map(ImportState.modelKey))
        func printer(_ models: [String]) -> SlicePreset? {
            models.lazy.compactMap { model in
                presets.printer.first { ImportState.isPreset($0.name, for: model, nozzle: "0.4") }
            }.first
        }
        // First an own printer that the file names, then each own printer, then the printer of the file.
        return printer(models.filter { ownKeys.contains(ImportState.modelKey($0)) }) ?? printer(own)
            ?? printer(models) ?? presets.printer.first { $0.name.contains("0.4") } ?? presets.printer.first
    }
}
