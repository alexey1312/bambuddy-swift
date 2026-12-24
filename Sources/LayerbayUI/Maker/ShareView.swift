#if os(iOS) || os(macOS)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The share extension: it saves a model to the server without the app.
    public struct ShareView: View {
        let services: AppServices
        let text: () async -> String
        let onClose: () -> Void
        @State var importer: ImportModel?
        @State var images: ImageLibrary?
        @State var isDisconnected = false

        public init(services: AppServices, text: @escaping () async -> String, onClose: @escaping () -> Void) {
            self.services = services
            self.text = text
            self.onClose = onClose
        }

        public var body: some View {
            Group {
                if let importer, let images {
                    let store = Store.of(importer)
                    ImportView(store: store, images: images)
                        .onChange(of: store.state.isOpen) { _, isOpen in
                            if !isOpen {
                                onClose()
                            }
                        }
                } else if isDisconnected {
                    EmptyNote(
                        icon: .server, title: L("No connection"),
                        text: L("Open Layerbay and connect to your server first."), button: L("Close"), action: onClose,
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minWidth: 320, minHeight: 320)
            .background(Color.app(.base))
            .language(services.preferences.loadLanguage())
            .task {
                guard importer == nil else { return }
                guard let session = services.store.load(), session.credential != nil else {
                    isDisconnected = true
                    return
                }
                let client = services.client(for: session)
                let model = ImportModel(
                    client: client,
                    clock: services.clock,
                    stopsWhenSaved: true,
                    open: services.open,
                )
                images = ImageLibrary(client: client)
                importer = model
                await model.send(.setLink(text()))
                model.send(.resolve)
            }
        }
    }
#endif
