import BambuddyAPI
import Foundation
import ReflexKit

/// The file whose layers are on the screen.
public struct LayersFile: Codable, Equatable, Sendable {
    /// The section that opened the screen. Its view shows it.
    public var origin: PrintJob.Origin
    public var source: PrintSource
    public var name: String

    public init(origin: PrintJob.Origin, source: PrintSource, name: String) {
        self.origin = origin
        self.source = source
        self.name = name
    }
}

public struct LayersState: Encodable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case loading, reading, ready, failed
    }

    public enum Look: String, Codable, Sendable, CaseIterable {
        /// All layers up to the selected one.
        case model
        /// Only the selected layer, from above.
        case layer
    }

    public enum Coloring: String, Codable, Sendable, CaseIterable {
        case kind, filament
    }

    /// nil when the screen is closed.
    public var file: LayersFile?
    public var plates: [PrintPlate] = []
    /// The number of the plate. nil when the file names no plates.
    public var plate: Int?
    public var phase = Phase.loading
    /// The bytes that the app has, and the size of the G-code.
    public var received = 0
    public var total: Int?
    public var plan: LayerPlan?
    /// The number of the selected layer. The first one is 1.
    public var layer = 1
    public var look = Look.model
    public var coloring = Coloring.kind
    public var hiddenKinds: Set<LineKind> = []
    /// The numbers of the filaments in the file. The first one is 0.
    public var hiddenFilaments: Set<Int> = []
    public var error: UserError?

    public init() {}

    public var count: Int {
        plan?.layers.count ?? 0
    }

    /// The top of the selected layer in mm.
    public var height: Double? {
        plan.flatMap { $0.layers.indices.contains(layer - 1) ? $0.layers[layer - 1].top : nil }
    }

    /// The part of the download from 0 to 1.
    public var progress: Double? {
        total.map { $0 > 0 ? min(1, Double(received) / Double($0)) : 0 }
    }
}

public enum LayersAction: Sendable {
    case selectPlate(Int)
    case setLayer(Int)
    /// Goes up or down by this number of layers.
    case step(Int)
    case setLook(LayersState.Look)
    case setColoring(LayersState.Coloring)
    case toggleKind(LineKind)
    case toggleFilament(Int)
    case showFirstLayer
    case showSupports
    case retry
    case close
}

public enum LayersMessage: Sendable {
    case open(LayersFile)
    case plates([PrintPlate])
    case progress(received: Int, total: Int?)
    case reading
    case plan(Result<LayerPlan, LayersFailure>)
}

public enum LayersFailure: Error, Equatable, Sendable {
    /// The file has no G-code for this plate, or its G-code has no layers.
    case noLayers
    case server(APIError)

    init(_ error: any Error) {
        self = switch error {
        case GCodeReader.Failure.noLayers, APIError.rejected(status: 404, _): .noLayers
        default: .server(APIError(error))
        }
    }
}

/// Shows the lines of a sliced file. It only reads: it changes no file and starts no print.
///
/// One effect has all the work for a plate. So a new plate, a new file or a close stops the old download,
/// and no old answer comes later.
public final class LayersModel: ScreenModel<LayersState, LayersAction, LayersMessage> {
    private static let work = "layers"

    private let client: BambuddyClient

    init(client: BambuddyClient, state: LayersState = LayersState()) {
        self.client = client
        super.init(initialState: state)
    }

    override public func update(_ state: inout LayersState, _ event: Event) -> Effect<LayersMessage> {
        switch event {
        case let .action(action): act(&state, action)
        case let .message(message): handle(&state, message)
        }
    }

    private func act(_ state: inout LayersState, _ action: LayersAction) -> Effect<LayersMessage> {
        guard let file = state.file else { return .none }
        switch action {
        case let .selectPlate(id):
            guard state.plate != id, state.plates.contains(where: { $0.id == id }) else { return .none }
            state.plate = id
            return load(&state, file)
        case .retry:
            guard state.phase == .failed else { return .none }
            return load(&state, file)
        case .close:
            state = LayersState()
            return .cancel(Self.work)
        default: select(&state, action)
        }
        return .none
    }

    /// The actions that need the layers.
    private func select(_ state: inout LayersState, _ action: LayersAction) {
        guard let plan = state.plan else { return }
        func layer(_ number: Int) -> Int {
            min(max(number, 1), state.count)
        }
        switch action {
        case let .setLayer(number): state.layer = layer(number)
        case let .step(count): state.layer = layer(state.layer + count)
        case let .setLook(look): state.look = look
        case let .setColoring(coloring): state.coloring = coloring
        case let .toggleKind(kind): state.hiddenKinds.formSymmetricDifference([kind])
        case let .toggleFilament(filament): state.hiddenFilaments.formSymmetricDifference([filament])
        case .showFirstLayer:
            // The check of the first layer needs all its lines.
            state.layer = 1
            state.look = .layer
            state.hiddenKinds = []
            state.hiddenFilaments = []
        case .showSupports:
            guard let last = plan.lastSupport else { return }
            state.layer = last + 1
            state.look = .model
            state.coloring = .kind
            state.hiddenKinds.subtract([.support, .supportInterface])
            state.hiddenFilaments = []
        case .selectPlate, .retry, .close: break
        }
    }

    private func handle(_ state: inout LayersState, _ message: LayersMessage) -> Effect<LayersMessage> {
        if case let .open(file) = message {
            state = LayersState()
            state.file = file
            return load(&state, file)
        }
        guard state.file != nil else { return .none }
        switch message {
        case .open: break
        case let .plates(plates):
            state.plates = plates
            state.plate = plates.first?.id
        case let .progress(received, total):
            guard state.phase == .loading else { return .none }
            state.received = max(received, state.received)
            state.total = total ?? state.total
        case .reading: state.phase = .reading
        case let .plan(.success(plan)):
            state.phase = .ready
            state.plan = plan
            state.layer = plan.layers.count
        case let .plan(.failure(failure)):
            state.phase = .failed
            state.error = switch failure {
            case .noLayers: UserError(.noLayers)
            case let .server(error): UserError(error)
            }
        }
        return .none
    }

    private func load(_ state: inout LayersState, _ file: LayersFile) -> Effect<LayersMessage> {
        state.phase = .loading
        state.received = 0
        state.total = nil
        // The memory of the old plate is free before the new one arrives.
        state.plan = nil
        state.error = nil
        state.hiddenKinds = []
        state.hiddenFilaments = []
        let known = state.plates.isEmpty ? nil : state.plate
        return .run(id: Self.work) { [client] send in
            var plate = known
            if known == nil {
                // Without the list, the server gives the first plate.
                let plates = await (try? client.plates(of: file.source)) ?? []
                guard !Task.isCancelled else { return }
                send(.plates(plates))
                plate = plates.first?.id
            }
            let selected = plate
            do {
                let plan = try await client.gcode(of: file.source, plate: selected) { received, total in
                    Task { @MainActor in send(.progress(received: received, total: total)) }
                } read: { copy in
                    await send(.reading)
                    return try await Self.read(copy)
                }
                send(.plan(.success(plan)))
            } catch {
                send(.plan(.failure(LayersFailure(error))))
            }
        }
    }

    /// A large file needs a second, so the work is not on the thread of the interface.
    private nonisolated static func read(_ file: URL) async throws -> LayerPlan {
        try GCodeReader.read(file)
    }
}
