import BambuddyAPI
import ReflexKit

public enum PairingAction: Sendable {
    case setAddress(String)
    case send
    case close
}

public enum PairingMessage: Sendable {
    case answer(PairingAnswer)
}

public struct PairingState: Equatable, Sendable {
    /// The number that is also on the Apple TV.
    public let number: String
    /// nil when the phone has no server to give.
    public let serverName: String?
    /// The address for the Apple TV: first the one of the phone.
    public var address: String
    public var isBusy = false
    public var isAddressWrong = false
    public var answer: PairingAnswer?

    /// The Apple TV did not reach the server, so the person can enter a different address.
    public var asksAddress = false

    /// The Apple TV reaches this address only with its own Tailscale.
    public var isTailnet: Bool {
        ServerAddress(address)?.isTailnet ?? false
    }

    public var canSend: Bool {
        serverName != nil && !isBusy && !address.isEmpty && answer != .accepted
    }
}

/// The phone gives its sign-in to an Apple TV, after a confirmation.
public final class PairingModel: ScreenModel<PairingState, PairingAction, PairingMessage> {
    private let offer: PairingOffer
    private let session: SavedSession?
    private let sender: any PairingSender
    private let onClose: @MainActor () -> Void

    init(
        offer: PairingOffer, session: SavedSession?, sender: any PairingSender,
        onClose: @escaping @MainActor () -> Void,
    ) {
        self.offer = offer
        self.session = session
        self.sender = sender
        self.onClose = onClose
        super.init(initialState: PairingState(
            number: offer.number, serverName: session?.title, address: session?.address.text ?? "",
        ))
    }

    override public func update(_ state: inout PairingState, _ event: Event) -> Effect<PairingMessage> {
        switch event {
        case let .action(.setAddress(text)):
            state.address = text
            state.isAddressWrong = false
            state.answer = nil
        case .action(.send):
            guard state.canSend, let session else { return .none }
            guard let address = ServerAddress(state.address) else {
                state.isAddressWrong = true
                return .none
            }
            state.isBusy = true
            state.isAddressWrong = false
            state.answer = nil
            let copy = SavedSession(
                address: address, credential: session.credential, name: session.name, isShared: true,
            )
            return .run(id: "send") { [sender, offer] send in
                await send(.answer(sender.send(copy, to: offer)))
            }
        case let .message(.answer(answer)):
            state.isBusy = false
            state.answer = answer
            if answer == .unreachable {
                state.asksAddress = true
            }
        case .action(.close):
            return .run { [onClose] _ in onClose() }
        }
        return .none
    }
}
