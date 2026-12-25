#if os(tvOS) || os(macOS)
    import BambuddyCore
    import CoreImage.CIFilterBuiltins
    import LayerbayDesign
    import SwiftUI

    /// The code that the camera of an iPhone reads.
    struct PairingCode: View {
        let offer: PairingOffer

        var body: some View {
            VStack(spacing: Space.large) {
                if let image = Self.image(offer.url) {
                    Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFit()
                        .padding(Space.large)
                        .frame(width: 460, height: 460)
                        .background(.white, in: RoundedRectangle(cornerRadius: Radius.card))
                }
                Text(L("Sign in with an iPhone")).role(.heading)
                Text(L("Point the camera at the code. Layerbay must be on the phone.")).role(.detail, .muted)
                Text(offer.number).role(.screen).steadyDigits().lineLimit(1)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
        }

        static func image(_ url: URL?) -> CGImage? {
            guard let url else { return nil }
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(url.absoluteString.utf8)
            filter.correctionLevel = "M"
            return filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
        }
    }
#endif

#if os(iOS) || os(macOS)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The question before the phone gives its sign-in to an Apple TV.
    struct PairingView: View {
        let store: PairingStore

        var state: PairingState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    Text(L("Sign in on the Apple TV")).role(.screen).accessibilityAddTraits(.isHeader)
                    if state.answer == .accepted {
                        Banner(text: L("Done. The Apple TV shows your printers."), tone: .active)
                        PillButton(title: L("Close")) { store.send(.close) }
                    } else if let server = state.serverName {
                        question(server)
                    } else {
                        Text(L("Connect this phone to your server first. Then read the code again.")).role(
                            .body,
                            .muted,
                        )
                        PillButton(title: L("Close")) { store.send(.close) }
                    }
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            .presentationDetents([.large])
            .sensoryFeedback(.success, trigger: state.answer) { $1 == .accepted }
            #if os(macOS)
                .frame(minWidth: 460, minHeight: 520)
            #endif
        }

        @ViewBuilder func question(_ server: String) -> some View {
            Text(L("The Apple TV gets the access of this phone to “%1”.", server)).role(.body, .muted)
            VStack(alignment: .leading, spacing: Space.tiny) {
                Text(state.number).role(.screen).steadyDigits()
                Text(L("Continue only if the Apple TV shows the same number.")).role(.detail, .muted)
            }
            InputField(
                L("Server address"), text: state.address, prompt: "192.168.1.20:8000", kind: .url, onSubmit: send,
            ) { store.send(.setAddress($0)) }
            if state.isAddressWrong {
                Banner(text: L("This is not a server address."), tone: .danger)
            } else if let problem {
                Banner(text: problem, tone: .danger)
            } else if state.needsHomeAddress {
                Banner(text: L("The Apple TV has no Tailscale in Layerbay. Enter the address of the server at home."))
            }
            PillButton(title: L("Sign in"), isBusy: state.isBusy) { store.send(.send) }.disabled(!state.canSend)
            PillButton(title: L("Cancel"), kind: .normal) { store.send(.close) }
        }

        func send() {
            store.send(.send)
        }

        var problem: String? {
            switch state.answer {
            case .unreachable: L("The Apple TV does not reach this address. Enter the address of the server at home.")
            case .refused: L("The server did not accept this sign-in.")
            case .noAnswer: L("The Apple TV does not answer. The two devices must be in the same network.")
            case .accepted, nil: nil
            }
        }
    }
#endif
