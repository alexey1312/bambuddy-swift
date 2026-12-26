import BambuddyAPI
import ReflexKit

public enum FirmwareAction: Sendable {
    case refresh
}

public enum FirmwareMessage: Sendable {
    case status(PrinterStatus)
    /// The second value is false when the owner of the server switched the check off.
    case loaded(FirmwareInfo?, Bool?)
}

/// What a person can know about a newer firmware.
public enum FirmwareNews: String, Codable, Sendable {
    case loading, newer, current
    /// The server does not look for a newer version.
    case off
    /// The server did not get the newest version, so the app does not say that the firmware is current.
    case unknown
}

public struct FirmwareState: Codable, Equatable, Sendable {
    /// The version that the printer reports.
    public var reported: String?
    public var info: FirmwareInfo?
    public var isOff = false
    public var isLoading = false

    public var version: String? {
        reported ?? info?.current
    }

    public var news: FirmwareNews {
        if let latest = info?.latest, let version, let isNewer = FirmwareInfo.isNewer(latest, than: version) {
            return isNewer ? .newer : .current
        }
        return isLoading ? .loading : isOff ? .off : .unknown
    }
}

/// Shows the firmware of one printer. The app does not install it and does not copy it.
public final class FirmwareModel: ScreenModel<FirmwareState, FirmwareAction, FirmwareMessage> {
    private let printer: Int
    private let client: BambuddyClient

    init(snapshot: PrinterSnapshot, client: BambuddyClient) {
        printer = snapshot.id
        self.client = client
        super.init(initialState: FirmwareState(reported: snapshot.status.firmware))
    }

    override public func update(_ state: inout FirmwareState, _ event: Event) -> Effect<FirmwareMessage> {
        switch event {
        case .action(.refresh):
            guard !state.isLoading else { return .none }
            state.isLoading = true
            return .run(id: "firmware") { [client, printer] send in
                // An error is not a message for a person: the app then only knows less.
                let info = try? await client.firmware(of: printer)
                let checks = info?.latest == nil ? try? await client.checksFirmware() : true
                send(.loaded(info, checks))
            }
        case let .message(.status(status)):
            // An offline printer keeps its last version.
            state.reported = status.firmware ?? state.reported
        case let .message(.loaded(info, checks)):
            state.isLoading = false
            state.info = info ?? state.info
            state.isOff = checks == false
        }
        return .none
    }
}
