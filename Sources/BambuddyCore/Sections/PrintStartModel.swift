import BambuddyAPI
import Foundation
import ReflexKit

/// The print that a different section wants to start.
public struct PrintJob: Codable, Equatable, Sendable {
    /// The section that opened the screen. Its view shows the sheet.
    public enum Origin: String, Codable, Sendable {
        case library, history, importer
    }

    public var origin: Origin
    public var source: PrintSource
    public var name: String
    /// The printer model of the file. nil when the file names none.
    public var model: String?
    /// The printer of the old print.
    public var printer: Int?

    public init(origin: Origin, source: PrintSource, name: String, model: String? = nil, printer: Int? = nil) {
        self.origin = origin
        self.source = source
        self.name = name
        self.model = model
        self.printer = printer
    }
}

public enum PrintStart: String, Codable, Sendable, CaseIterable {
    case whenFree, atTime, byHand
}

public enum PrintStartAction: Sendable {
    case selectPrinter(Int)
    case selectPlate(Int)
    /// false lets the server select the slots.
    case setOwnSlots(Bool)
    case selectSlot(filament: Int, slot: Int)
    /// Shows the slots for this color. The same color again hides them.
    case openColor(Int)
    case setCopies(Int)
    case setStart(PrintStart)
    case setDate(Date)
    case setOptions(PrintOptions)
    case confirm
    case cancel
    /// Reads the plates again after an error.
    case reload
    case dismissError
}

public enum PrintStartMessage: Sendable {
    case open(PrintJob)
    case printers([PrinterSnapshot])
    case plates(Result<[PrintPlate], APIError>)
    case colors(plate: Int, [PlateFilament])
    case defaults(PrintOptions)
    case sent(printer: String, APIError?)
}

public struct PrintStartState: Codable, Equatable, Sendable {
    public static let mostCopies = 99

    /// nil when the screen is closed.
    public var job: PrintJob?
    public var printers: [PrinterSnapshot] = []
    public var printer: Int?
    public var isLoading = false
    /// nil when the server did not give them.
    public var plates: [PrintPlate]?
    public var plate: Int?
    /// The person selects the slots, not the server.
    public var hasOwnSlots = false
    /// The slot for each color of the plate.
    public var slots: [Int: Int] = [:]
    /// The color whose slots are visible.
    public var openColor: Int?
    public var copies = 1
    public var start = PrintStart.whenFree
    public var date: Date?
    /// The person confirmed a time that is over.
    public var isDateOver = false
    /// Only the options that the person changed.
    public var options = PrintOptions()
    public var defaults = PrintOptions()
    public var isSending = false
    /// Why the plates are missing. The print is possible without them.
    public var platesError: UserError?
    /// Why the server did not take the print.
    public var error: UserError?
    /// The server did not answer, so the print can be in the queue.
    public var canBeInQueue = false

    public init() {}

    public var selectedPrinter: PrinterSnapshot? {
        printers.first { $0.id == printer }
    }

    public var selectedPlate: PrintPlate? {
        plates?.first { $0.id == plate }
    }

    /// The colors that need a slot.
    public var colors: [PlateFilament] {
        selectedPlate?.filaments.filter(\.isUsed) ?? []
    }

    /// The first color that stops the print.
    public var colorWithoutSlot: PlateFilament? {
        hasOwnSlots ? colors.first { slots[$0.id] == nil } : nil
    }

    /// The time of all copies.
    public var totalSeconds: Int? {
        selectedPlate?.seconds.map { $0 * copies }
    }

    public var totalGrams: Double? {
        selectedPlate?.grams.map { $0 * Double(copies) }
    }

    /// The next evening and the next morning.
    public static func quickDates(after now: Date, calendar: Calendar = .current) -> [Date] {
        [23, 7].compactMap {
            calendar.nextDate(after: now, matching: DateComponents(hour: $0, minute: 0), matchingPolicy: .nextTime)
        }.sorted()
    }

    public var hasTwoNozzles: Bool {
        selectedPrinter?.status.secondNozzle != nil
    }

    /// The values that the print gets.
    public var shownOptions: PrintOptions {
        options.filled(from: defaults)
    }

    /// The slots with filament that can print this color.
    public func choices(for color: PlateFilament) -> [FilamentSlot] {
        guard let status = selectedPrinter?.status else { return [] }
        let units = status.units.filter { unit in
            guard let nozzle = unit.nozzle, let needed = color.nozzle else { return true }
            return nozzle == needed
        }
        return (units.flatMap(\.slots) + status.external).filter { !$0.isEmpty }
    }

    public var canConfirm: Bool {
        printer != nil && !isSending && !isLoading
            && colorWithoutSlot == nil
    }

    /// nil when the file names no printer model.
    public func fits(_ printer: Printer) -> Bool? {
        job?.model.flatMap { StoredFile(id: 0, filename: "", printerModel: $0).fits(printer) }
    }

    /// Fills in the slots with the material and the nearest color. A color without this material stays open.
    mutating func matchSlots() {
        slots = [:]
        openColor = nil
        guard hasOwnSlots else { return }
        for color in colors {
            slots[color.id] = choices(for: color)
                .filter { Self.isSame($0.material, color.material) }
                .min { Self.distance($0.color, color.color) < Self.distance($1.color, color.color) }?.id
        }
        openColor = colorWithoutSlot?.id
    }

    /// "PLA Basic" and "PLA" are the same material, "PLA-CF" is a different one.
    public static func isSame(_ left: String?, _ right: String?) -> Bool {
        func base(_ text: String?) -> String? {
            text?.uppercased().split(separator: " ").first.map(String.init)
        }
        return base(left) != nil && base(left) == base(right)
    }

    static func distance(_ left: String?, _ right: String?) -> Int {
        guard let left = left.flatMap({ Int($0, radix: 16) }), let right = right.flatMap({ Int($0, radix: 16) }) else {
            return .max
        }
        return [16, 8, 0].map { shift in
            let part = (left >> shift & 255) - (right >> shift & 255)
            return part * part
        }.reduce(0, +)
    }
}

/// The screen before a print: printer, plate, slots, copies, time and options.
public final class PrintStartModel: ScreenModel<PrintStartState, PrintStartAction, PrintStartMessage> {
    /// The section that opened the screen shows the name of the printer.
    var onSent: (@MainActor (PrintJob, String) -> Void)?

    private let client: BambuddyClient
    private let clock: any AppClock

    init(client: BambuddyClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
        super.init(initialState: PrintStartState())
    }

    override public func update(_ state: inout PrintStartState, _ event: Event) -> Effect<PrintStartMessage> {
        switch event {
        case let .action(action): act(&state, action)
        case let .message(message): handle(&state, message)
        }
    }

    private func act(_ state: inout PrintStartState, _ action: PrintStartAction) -> Effect<PrintStartMessage> {
        guard state.job != nil, !state.isSending else { return .none }
        switch action {
        case let .selectPrinter(id):
            guard state.printers.contains(where: { $0.id == id }), state.printer != id else { return .none }
            state.printer = id
            state.matchSlots()
        case let .selectPlate(id):
            guard state.plate != id, state.plates?.contains(where: { $0.id == id }) == true else { return .none }
            state.plate = id
            state.matchSlots()
            return loadColors(state)
        case let .setOwnSlots(isOn):
            state.hasOwnSlots = isOn && !state.colors.isEmpty
            state.matchSlots()
        case let .selectSlot(filament, slot):
            guard state.hasOwnSlots, let color = state.colors.first(where: { $0.id == filament }),
                  state.choices(for: color).contains(where: { $0.id == slot })
            else { return .none }
            state.slots[filament] = slot
            state.openColor = state.colorWithoutSlot?.id ?? filament
        case let .openColor(id):
            guard state.hasOwnSlots, state.colors.contains(where: { $0.id == id }) else { return .none }
            state.openColor = state.openColor == id ? nil : id
        case let .setCopies(count): state.copies = min(max(count, 1), PrintStartState.mostCopies)
        case let .setStart(start):
            state.start = start
            state.isDateOver = false
            if start == .atTime, state.date == nil {
                state.date = PrintStartState.quickDates(after: clock.now()).first
            }
        case let .setDate(date):
            state.date = date
            state.isDateOver = false
        case let .setOptions(options): state.options = options
        case .confirm: return confirm(&state)
        case .cancel: return close(&state)
        case .reload: return loadPlates(&state)
        case .dismissError:
            state.error = nil
            state.canBeInQueue = false
        }
        return .none
    }

    private func confirm(_ state: inout PrintStartState) -> Effect<PrintStartMessage> {
        guard state.canConfirm, let job = state.job, let printer = state.selectedPrinter else { return .none }
        var order = PrintOrder(source: job.source, printer: printer.id)
        order.plate = state.plate
        order.trays = state.hasOwnSlots ? state.slots : nil
        order.copies = state.copies
        order.options = state.options
        order.waitsForPerson = state.start == .byHand
        if state.start == .atTime {
            guard let date = state.date, date > clock.now() else {
                state.isDateOver = true
                return .none
            }
            order.startsAt = date
        }
        state.isSending = true
        state.error = nil
        state.canBeInQueue = false
        return .run(id: "send") { [client, order] send in
            switch await attempt({ try await client.startPrint(order) }) {
            case .success: send(.sent(printer: printer.printer.name, nil))
            case let .failure(error): send(.sent(printer: printer.printer.name, error))
            }
        }
    }

    private func close(_ state: inout PrintStartState) -> Effect<PrintStartMessage> {
        let printers = state.printers
        state = PrintStartState()
        state.printers = printers
        return .merge(.cancel("plates"), .cancel("colors"), .cancel("defaults"), .cancel("send"))
    }

    private func handle(_ state: inout PrintStartState, _ message: PrintStartMessage) -> Effect<PrintStartMessage> {
        switch message {
        case let .open(job):
            // The server can have the first print already. Its answer closes the screen.
            guard !state.isSending else { return .none }
            let end = close(&state)
            state.job = job
            let known = state.printers.first { $0.id == job.printer }
            let fitting = state.printers.first { state.fits($0.printer) == true }
            let only = state.printers.count == 1 ? state.printers.first : nil
            state.printer = (known ?? fitting ?? only)?.id
            return .merge(end, loadPlates(&state), .run(id: "defaults") { [client] send in
                if let options = try? await client.defaultPrintOptions() {
                    send(.defaults(options))
                }
            })
        case let .printers(printers):
            state.printers = printers
            if state.selectedPrinter == nil {
                state.printer = nil
            }
            // A person can take a spool out while the screen is open.
            let gone = state.colors.filter { color in
                !state.choices(for: color).contains { $0.id == state.slots[color.id] }
            }
            for color in gone {
                state.slots[color.id] = nil
            }
        case let .plates(.success(plates)):
            state.isLoading = false
            state.plates = plates
            state.plate = plates.first?.id
            return loadColors(state)
        case .plates(.failure(.cancelled)): break
        case let .plates(.failure(error)):
            state.isLoading = false
            state.platesError = UserError(error)
        case let .colors(plate, colors):
            guard let index = state.plates?.firstIndex(where: { $0.id == plate }), !colors.isEmpty else { return .none }
            let old = state.colors
            state.plates?[index].filaments = colors
            if state.plate == plate, state.colors != old {
                state.matchSlots()
            }
        case let .defaults(options): state.defaults = options
        case let .sent(printer, error):
            state.isSending = false
            guard error == nil, let job = state.job else {
                state.error = error.map(UserError.init)
                state.canBeInQueue = error == .unreachable
                return .none
            }
            return .merge(close(&state), .run { [weak self] _ in self?.onSent?(job, printer) })
        }
        return .none
    }

    private func loadPlates(_ state: inout PrintStartState) -> Effect<PrintStartMessage> {
        guard let source = state.job?.source else { return .none }
        state.isLoading = true
        state.platesError = nil
        return .run(id: "plates") { [client] send in
            await send(.plates(attempt { try await client.plates(of: source) }))
        }
    }

    /// Only this answer names the nozzle of each color. The other printers do not need it.
    private func loadColors(_ state: PrintStartState) -> Effect<PrintStartMessage> {
        guard let source = state.job?.source, let plate = state.plate, state.printers.contains(where: {
            $0.status.secondNozzle != nil
        }) else { return .cancel("colors") }
        return .run(id: "colors") { [client] send in
            if let colors = try? await client.filaments(of: source, plate: plate) {
                send(.colors(plate: plate, colors))
            }
        }
    }
}

extension PrintStartModel: IntrospectionProviding {
    private struct Pick: Decodable {
        let filament, slot: Int
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "printStart",
            state: state,
            actions: [
                IntrospectionAction("selectPrinter", "id", Int.self) { self.send(.selectPrinter($0)) },
                IntrospectionAction("selectPlate", "id", Int.self) { self.send(.selectPlate($0)) },
                IntrospectionAction("setOwnSlots", "isOn", Bool.self) { self.send(.setOwnSlots($0)) },
                IntrospectionAction("selectSlot", "pick", Pick.self) {
                    self.send(.selectSlot(filament: $0.filament, slot: $0.slot))
                },
                IntrospectionAction("openColor", "id", Int.self) { self.send(.openColor($0)) },
                IntrospectionAction("setCopies", "count", Int.self) { self.send(.setCopies($0)) },
                IntrospectionAction("setStart", "start", PrintStart.self) { self.send(.setStart($0)) },
                IntrospectionAction("setDelay", "minutes", Int.self) { [clock] in
                    self.send(.setDate(clock.now().addingTimeInterval(Double($0) * 60)))
                },
                IntrospectionAction("setOptions", "options", PrintOptions.self) { self.send(.setOptions($0)) },
                IntrospectionAction("confirm") { self.send(.confirm) },
                IntrospectionAction("cancel") { self.send(.cancel) },
                IntrospectionAction("reload") { self.send(.reload) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}
