#if os(tvOS)
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    /// The TV shows the cameras of all printers on one wall. The remote opens a printer.
    public struct TVRootView: View {
        let app: AppModel
        let store: AppStore
        @Environment(\.scenePhase) private var scenePhase

        public init(_ app: AppModel) {
            self.app = app
            store = Store.of(app)
        }

        public var body: some View {
            Group {
                switch store.state.route {
                case .starting:
                    Color.app(.group).ignoresSafeArea()
                case .connection:
                    if let connection = app.connection {
                        TVConnectionView(store: Store.of(connection))
                    }
                case .main:
                    if let main = app.main {
                        TVWallView(main: main).id(ObjectIdentifier(main))
                    }
                }
            }
            .preferredColorScheme(.dark)
            .language(store.state.language)
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    store.send(.enterForeground)
                } else if phase == .background {
                    store.send(.enterBackground)
                }
            }
        }
    }
#endif
