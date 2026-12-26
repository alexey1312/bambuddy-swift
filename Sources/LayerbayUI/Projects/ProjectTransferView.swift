#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import Foundation
    import LayerbayDesign
    import SwiftUI

    #if os(Android)
        import SkipKit
    #else
        import UniformTypeIdentifiers
    #endif

    /// The dialog of an export or an import, and the choice of a file with a project.
    struct ProjectTransfers: ViewModifier {
        let main: MainModel
        let store: ProjectTransferStore
        @Binding var picks: Bool
        #if os(Android)
            @State var url: URL?
            @State var name: String?
            @State var kind: String?
        #endif

        init(main: MainModel, picks: Binding<Bool>) {
            self.main = main
            store = Store.of(main.projectTransfer)
            _picks = picks
        }

        func body(content: Content) -> some View {
            picker(content)
                .sheet(isPresented: Binding(
                    get: { store.state.isExportOpen }, set: { if !$0 { store.send(.closeExport) } },
                )) {
                    ProjectExportView(model: main.projectTransfer)
                }
                .sheet(isPresented: Binding(
                    get: { store.state.phase != nil }, set: { if !$0 { store.send(.closeImport) } },
                )) {
                    ProjectImportView(store: store)
                }
        }

        #if os(Android)
            func picker(_ content: some View) -> some View {
                content
                    .withDocumentPicker(
                        isPresented: $picks, allowedContentTypes: [.data], selectedDocumentURL: $url,
                        selectedFilename: $name, selectedFileMimeType: $kind,
                    )
                    .onChange(of: url) { _, picked in
                        guard let picked else { return }
                        store.send(.selectImport(PickedFile(url: picked, name: name, isCopy: true)))
                        url = nil
                    }
            }
        #else
            func picker(_ content: some View) -> some View {
                // The library has its own choice of a file in this content. Only separate views can have two of them.
                content.background {
                    Color.clear.fileImporter(isPresented: $picks, allowedContentTypes: [.zip, .json]) { result in
                        if case let .success(url) = result {
                            store.send(.selectImport(PickedFile(url: url)))
                        }
                    }
                }
            }
        #endif
    }

    /// The frame of both dialogs.
    struct TransferPage<Content: View>: View {
        let title: String
        let isBusy: Bool
        @ViewBuilder let content: () -> Content

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    Text(title).role(.screen).accessibilityAddTraits(.isHeader)
                    content()
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 440, height: 400)
            #endif
                .presentationDetents([.medium, .large])
                .interactiveDismissDisabled(isBusy)
        }
    }

    struct ProjectExportView: View {
        let model: ProjectTransferModel
        let store: ProjectTransferStore
        @State var saves = false

        init(model: ProjectTransferModel) {
            self.model = model
            store = Store.of(model)
        }

        var state: ProjectTransferState {
            store.state
        }

        var body: some View {
            TransferPage(
                title: state.exported == nil ? L("Export the project") : L("The file is ready"),
                isBusy: false,
            ) {
                if let error = state.exportError {
                    Banner(text: error.message, tone: .danger)
                    close
                } else if state.isExporting {
                    ProgressView().frame(maxWidth: .infinity)
                    Text(L("The server makes the file. Large models need some time.")).role(.detail, .muted)
                    PillButton(title: L("Cancel"), kind: .normal) { store.send(.closeExport) }
                } else if let name = state.exported, let file = model.file {
                    Text(name).role(.label)
                    ready(file)
                    close
                } else {
                    Text(L("The file has the goals, the notes and the parts of the project, but no prints."))
                        .role(.body, .muted)
                    PillButton(title: L("With the models")) { store.send(.export(withFiles: true)) }
                    PillButton(title: L("Without the models"), kind: .normal) { store.send(.export(withFiles: false)) }
                    PillButton(title: L("Cancel"), kind: .normal) { store.send(.closeExport) }
                }
            }
        }

        var close: some View {
            PillButton(title: L("Close"), kind: .normal) { store.send(.closeExport) }
        }

        #if os(Android)
            func ready(_ file: URL) -> some View {
                PillButton(title: L("Save the file"), icon: .save) { saves = true }
                    .withDocumentExporter(isPresented: $saves, contentType: .data, documentURL: file)
            }
        #else
            @ViewBuilder func ready(_ file: URL) -> some View {
                #if os(macOS)
                    PillButton(title: L("Save the file"), icon: .save) { saves = true }
                        // The app has no use for its copy after the dialog.
                        .fileMover(isPresented: $saves, file: file) { result in
                            if case .success = result {
                                store.send(.closeExport)
                            }
                        }
                    share(file, .normal)
                #else
                    share(file, .primary)
                #endif
            }

            func share(_ file: URL, _ kind: PillButton.Kind) -> some View {
                ShareLink(item: file) { PillButton(title: L("Share the file"), kind: kind) {}.face }
                    .pressable()
            }
        #endif
    }

    struct ProjectImportView: View {
        let store: ProjectTransferStore

        var state: ProjectTransferState {
            store.state
        }

        var body: some View {
            TransferPage(title: L("Import a project"), isBusy: state.phase == .sending) {
                Text(state.importName).role(.label)
                if let problem = state.problem {
                    Banner(
                        text: problem == .type
                            ? L("A project is a ZIP or a JSON file from the export of Bambuddy.")
                            : L("This file has no project."),
                    )
                } else if let failure = state.failure {
                    Banner(text: message(failure), tone: .danger)
                } else {
                    Text(L("The server makes a new project from this file. Each import makes one more project."))
                        .role(.body, .muted)
                }
                if state.phase == .ready, state.problem == nil, state.failure != .unreadable {
                    PillButton(title: state.failure == nil ? L("Import") : L("Import again")) {
                        store.send(.confirmImport)
                    }
                }
                if state.phase == .sending || state.phase == .reading {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    PillButton(title: L("Close"), kind: .normal) { store.send(.closeImport) }
                }
            }
        }

        func message(_ failure: UploadFailure) -> String {
            failure == .unknown
                ? L("The connection ended. Look in the list of projects: the project can be there.")
                : failure.message
        }
    }
#endif
