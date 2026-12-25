import BambuddyAPI
import Foundation
import ReflexKit

/// The state of the connection to Tailscale inside the app.
public enum TailnetStatus: Equatable, Sendable {
    case off, starting, on, failed
    /// The user signs in on this page.
    case needsSignIn(URL)
}

/// The app is a device in the network of the user. The VPN of the system can stay off.
public protocol TailnetAccess: Sendable {
    /// The user signed in before. The answer needs no network.
    var isJoined: Bool { get }
    /// Starts the connection. The stream ends after `on` or `failed`.
    func join() -> AsyncStream<TailnetStatus>
    /// Removes the device from the network and deletes its keys.
    func leave() async
}

public enum TailnetAction: Sendable {
    case join, cancel, leave
    /// Opens the page of the sign-in again.
    case openPage
}

public enum TailnetMessage: Sendable {
    case status(TailnetStatus)
}

public struct TailnetState: Equatable, Sendable {
    public var status: TailnetStatus

    public var isBusy: Bool {
        switch status {
        case .starting, .needsSignIn: true
        case .off, .on, .failed: false
        }
    }
}

public final class TailnetModel: ScreenModel<TailnetState, TailnetAction, TailnetMessage> {
    private let access: any TailnetAccess
    private let open: OpenURL
    var onJoin: (@MainActor () -> Void)?

    init(access: any TailnetAccess, open: @escaping OpenURL) {
        self.access = access
        self.open = open
        super.init(initialState: TailnetState(status: access.isJoined ? .on : .off))
    }

    override public func update(_ state: inout TailnetState, _ event: Event) -> Effect<TailnetMessage> {
        switch event {
        case .action(.join):
            guard !state.isBusy, state.status != .on else { return .none }
            state.status = .starting
            return .run(id: "join") { [access] send in
                for await status in access.join() {
                    await send(.status(status))
                }
            }
        case .action(.cancel):
            guard state.isBusy else { return .none }
            state.status = .off
            return .merge(.cancel("join"), remove())
        case .action(.leave):
            guard state.status == .on else { return .none }
            state.status = .off
            return remove()
        case .action(.openPage):
            guard case let .needsSignIn(page) = state.status else { return .none }
            return .run { [open] _ in open(page) }
        case let .message(.status(status)):
            guard state.isBusy, state.status != status else { return .none }
            state.status = status
            switch status {
            case let .needsSignIn(page): return .run { [open] _ in open(page) }
            case .on: return .run { [weak self] _ in self?.onJoin?() }
            case .off, .starting, .failed: return .none
            }
        }
    }

    private func remove() -> Effect<TailnetMessage> {
        .run { [access] _ in await access.leave() }
    }
}
