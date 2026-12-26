#if os(iOS) || os(macOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The interface of the app: the connection screen or the sections of a server.
    public struct RootView: View {
        let app: AppModel
        let store: AppStore
        @Environment(\.scenePhase) var scenePhase

        public init(_ app: AppModel) {
            self.app = app
            store = Store.of(app)
        }

        public var body: some View {
            ZStack {
                switch store.state.route {
                case .starting:
                    Color.app(.group)
                case .connection:
                    if let connection = app.connection {
                        ConnectionView(store: Store.of(connection), tailnet: connection.tailnet)
                    }
                case .main:
                    if let main = app.main {
                        MainView(main).id(ObjectIdentifier(main))
                    }
                }
                if let tour = app.tour, store.state.isTourOpen {
                    TourView(store: Store.of(tour)).transition(.opacity)
                }
            }
            .tint(Color.app(.accent))
            .language(store.state.language)
            .animation(.smooth(duration: Motion.roll), value: store.state.route)
            .animation(.smooth(duration: Motion.roll), value: store.state.isTourOpen)
            .sensoryFeedback(.success, trigger: store.state.successes)
            #if os(iOS) || os(macOS)
                .sheet(isPresented: Binding(
                    get: { store.state.pairing != nil }, set: { if !$0 { store.send(.closePairing) } },
                )) {
                    if let pairing = app.pairing {
                        PairingView(store: Store.of(pairing)).language(store.state.language)
                    }
                }
                .onOpenURL { url in
                    if url.isFileURL {
                        store.send(.openFile(PickedFile(opened: url)))
                    } else if let printer = PrinterLink.printer(in: url) {
                        store.send(.openPrinter(printer))
                    } else if let offer = PairingOffer(url) {
                        store.send(.openPairing(offer))
                    }
                }
            #endif
                .onChange(of: scenePhase) { _, phase in
                    #if os(macOS)
                        // A Mac window without the focus is still visible.
                        store.send(.enterForeground)
                    #else
                        if phase == .active {
                            store.send(.enterForeground)
                        } else if phase == .background {
                            store.send(.enterBackground)
                        }
                    #endif
                }
        }
    }
#endif
