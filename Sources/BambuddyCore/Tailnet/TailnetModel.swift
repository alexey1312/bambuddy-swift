import BambuddyAPI
import Foundation
import ReflexKit

/// The state of the connection to Tailscale inside the app.
public enum TailnetStatus: Equatable, Sendable {
    case off, starting, on, failed
    /// The user signs in on this page.
    case needsSignIn(URL)
}

/// The network that the app belongs to.
public struct TailnetNetwork: Codable, Equatable, Sendable {
    /// The user's own control server, for example Headscale. nil is the server of Tailscale.
    public var control: URL?
    /// The servers with other names than `.ts.net` that the user connected through the network.
    public var hosts: [String]

    public init(control: URL? = nil, hosts: [String] = []) {
        self.control = control
        self.hosts = hosts
    }

    /// The requests to this host go through the network.
    public func contains(_ host: String) -> Bool {
        ServerAddress.isTailnet(host) || hosts.contains(host.lowercased())
    }
}

/// The app is a device in the network of the user. The VPN of the system can stay off.
public protocol TailnetAccess: Sendable {
    /// nil before the first sign-in. The answer needs no network.
    var network: TailnetNetwork? { get }
    /// Starts the connection. The stream ends after `on` or `failed`.
    /// A different control server replaces the network from before.
    func join(host: String, control: URL?) -> AsyncStream<TailnetStatus>
    /// Removes the device from the network and deletes its keys.
    func leave() async
}

public enum TailnetAction: Sendable {
    /// The host is the server that the user wants to reach.
    case join(host: String)
    case cancel, leave
    /// Opens the page of the sign-in again.
    case openPage
    case setOwnControl(Bool)
    case setControl(String)
}

public enum TailnetMessage: Sendable {
    case status(TailnetStatus)
}

public struct TailnetState: Equatable, Sendable {
    public var status: TailnetStatus
    /// The network that the app belongs to now.
    public var network: TailnetNetwork?
    public var hasOwnControl: Bool
    public var control: String
    public var isControlWrong = false

    public var isBusy: Bool {
        switch status {
        case .starting, .needsSignIn: true
        case .off, .on, .failed: false
        }
    }

    /// The requests to this host go through the network.
    public func covers(_ host: String) -> Bool {
        status == .on && network?.contains(host) == true
    }
}

public final class TailnetModel: ScreenModel<TailnetState, TailnetAction, TailnetMessage> {
    private let access: any TailnetAccess
    private let open: OpenURL
    var onJoin: (@MainActor () -> Void)?

    init(access: any TailnetAccess, open: @escaping OpenURL) {
        self.access = access
        self.open = open
        let network = access.network
        super.init(initialState: TailnetState(
            status: network == nil ? .off : .on, network: network,
            hasOwnControl: network?.control != nil, control: network?.control?.absoluteString ?? "",
        ))
    }

    override public func update(_ state: inout TailnetState, _ event: Event) -> Effect<TailnetMessage> {
        switch event {
        case let .action(.setOwnControl(isOn)):
            state.hasOwnControl = isOn
            state.isControlWrong = false
        case let .action(.setControl(text)):
            state.control = text
            state.isControlWrong = false
        case let .action(.join(host)):
            return join(&state, host)
        case .action(.cancel):
            guard state.isBusy else { return .none }
            state.status = .off
            state.network = nil
            return .merge(.cancel("join"), remove())
        case .action(.leave):
            guard state.status == .on else { return .none }
            state.status = .off
            state.network = nil
            return remove()
        case .action(.openPage):
            guard case let .needsSignIn(page) = state.status else { return .none }
            return .run { [open] _ in open(page) }
        case let .message(.status(status)):
            guard state.isBusy, state.status != status else { return .none }
            state.status = status
            switch status {
            case let .needsSignIn(page): return .run { [open] _ in open(page) }
            case .on:
                state.network = access.network
                return .run { [weak self] _ in self?.onJoin?() }
            case .off, .starting, .failed: return .none
            }
        }
        return .none
    }

    private func join(_ state: inout TailnetState, _ host: String) -> Effect<TailnetMessage> {
        guard !host.isEmpty, !state.isBusy, !state.covers(host) else { return .none }
        var control: URL?
        if state.hasOwnControl {
            guard let address = ServerAddress(state.control) else {
                state.isControlWrong = true
                return .none
            }
            control = address.url
        }
        state.status = .starting
        return .run(id: "join") { [access] send in
            for await status in access.join(host: host.lowercased(), control: control) {
                await send(.status(status))
            }
        }
    }

    private func remove() -> Effect<TailnetMessage> {
        .run { [access] _ in await access.leave() }
    }
}
