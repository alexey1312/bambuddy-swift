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
    #if os(iOS)
        import UIKit
    #endif

    extension PickedFile {
        /// iOS puts a file from a different app into the folder of this app. The app deletes this copy.
        init(opened url: URL) {
            self.init(url: url, isCopy: url.pathComponents.contains("Inbox"))
        }
    }

    extension View {
        /// The button for a file of the device, and the dialog of its upload.
        func uploads(_ main: MainModel, isShown: Bool) -> some View {
            modifier(Uploads(main: main, isShown: isShown))
        }
    }

    struct Uploads: ViewModifier {
        let main: MainModel
        let isShown: Bool
        let store: UploadStore
        #if os(Android)
            @State var url: URL?
            @State var name: String?
            @State var kind: String?
        #elseif os(iOS)
            @State private var canPick = false
        #endif

        init(main: MainModel, isShown: Bool) {
            self.main = main
            self.isShown = isShown
            store = Store.of(main.upload)
        }

        func body(content: Content) -> some View {
            picker(
                content
                    .toolbar {
                        if isShown {
                            ToolbarItem(placement: .primaryAction) {
                                Button { store.send(.choose) } label: { Icon.plus.bar }
                                    .accessibilityLabel(Text(L("Send a file")))
                            }
                        }
                    },
            )
            .sheet(isPresented: Binding(
                get: { store.state.isOpen }, set: { if !$0 { store.send(.close) } },
            )) {
                UploadView(store: store)
            }
        }

        /// The menu of the icon opens the files too, so this is state of the core.
        var picks: Binding<Bool> {
            Binding(get: { picksNow }, set: { store.send($0 ? .choose : .cancelChoice) })
        }

        private var picksNow: Bool {
            #if os(iOS)
                store.state.isChoosing && canPick
            #else
                store.state.isChoosing
            #endif
        }

        #if os(iOS)
            /// The system ignores a picker below another sheet, so the picker waits until that sheet is closed.
            private func waitForSheets() async {
                canPick = false
                while store.state.isChoosing, Self.hasSheet {
                    try? await Task.sleep(for: .milliseconds(100))
                    if Task.isCancelled {
                        return
                    }
                }
                canPick = store.state.isChoosing
            }

            private static var hasSheet: Bool {
                UIApplication.shared.connectedScenes.contains { scene in
                    (scene as? UIWindowScene)?.windows
                        .contains { $0.rootViewController?.presentedViewController != nil }
                        == true
                }
            }
        #endif

        #if os(Android)
            func picker(_ content: some View) -> some View {
                content
                    .withDocumentPicker(
                        isPresented: picks, allowedContentTypes: [.data], selectedDocumentURL: $url,
                        selectedFilename: $name, selectedFileMimeType: $kind,
                    )
                    .onChange(of: url) { _, picked in
                        guard let picked else { return }
                        // The package makes a copy in the cache of the app.
                        store.send(.select(PickedFile(url: picked, name: name, isCopy: true)))
                        url = nil
                    }
            }
        #else
            func picker(_ content: some View) -> some View {
                content
                    // The model tells why a file does not fit. A gray file in the list tells nothing.
                    .fileImporter(isPresented: picks, allowedContentTypes: [.data]) { result in
                        if case let .success(url) = result {
                            store.send(.select(PickedFile(url: url)))
                        }
                    }
                #if os(iOS)
                    .task(id: store.state.isChoosing) { await waitForSheets() }
                #endif
                #if os(macOS)
                    .dropDestination(for: URL.self) { urls, _ in
                        guard isShown, let url = urls.first, url.isFileURL else { return false }
                        store.send(.select(PickedFile(url: url)))
                        return true
                }
                #endif
            }
        #endif
    }

    extension UploadProblem {
        var message: String {
            switch self {
            case .type: L("The library takes 3MF, STL and STEP files.")
            case .plainGCode:
                L("The printer needs a sliced 3MF file. Export the plate from the slicer as “.gcode.3mf”.")
            case .damaged: L("The file is damaged: a 3MF file must be a ZIP file. Export it again.")
            case .empty: L("The file is empty.")
            }
        }
    }

    extension UploadFailure {
        var message: String {
            switch self {
            case .unreadable: L("The app cannot read the file. Select it again, and check the free space.")
            case .tooLarge: L("The file is too large for the server or for a proxy before it.")
            case .notArrived: L("The connection ended, and the file is not in the library. Send it again.")
            case .unknown:
                L("The connection ended. The file can be in the library: look there before you send it again.")
            case let .server(error): error.message
            }
        }
    }

    /// One file on its way from the device to the library.
    struct UploadView: View {
        let store: UploadStore

        var state: UploadState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    Text(state.phase == .done ? L("The file is in the library") : L("Send a file")).role(.screen)
                        .accessibilityAddTraits(.isHeader)
                    file
                    notes
                    if state.phase == .ready, state.problem == nil {
                        folder
                    }
                    buttons
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 440, height: 460)
            #endif
                .presentationDetents([.medium, .large])
                .interactiveDismissDisabled(state.isBusy)
        }

        var file: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                HStack(spacing: Space.medium) {
                    IconView(state.phase == .done ? .check : .models).role(.heading, .accent)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(state.name).role(.label)
                        Text(Words.list(FileName.kind(state.name), state.size > 0 ? Words.size(state.size) : nil))
                            .role(.detail, .muted)
                    }
                    Spacer(minLength: 0)
                    if state.phase == .reading {
                        ProgressView()
                    }
                }
                .spokenAsOne()
                if state.isBusy {
                    ProgressView(value: state.progress).tint(Color.app(.accent)).accessibilityHidden(true)
                    Text(status).role(.detail, .muted).steadyDigits()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Space.regular)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        }

        var status: String {
            if state.phase == .checking {
                return L("The connection ended. The app looks for the file on the server.")
            }
            // The server reads the file after the last byte, and this takes some time.
            guard state.progress < 1 else { return L("The server reads the file.") }
            return L("Sent: %1", "\(Int(state.progress * 100))%")
        }

        @ViewBuilder var notes: some View {
            if let problem = state.problem {
                Banner(text: problem.message)
            } else if state.hasNewName, state.phase == .ready {
                Banner(
                    text: L("The server does not accept some characters. This is the corrected name."),
                    tone: .active,
                )
            }
            if let failure = state.failure {
                Banner(text: failure.message, tone: .danger)
            }
            if state.sameAs != nil {
                Banner(text: L("The library already had a file with the same content."))
            }
        }

        var folder: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                AdaptiveRow(spacing: Space.medium) {
                    Text(L("Folder")).role(.label)
                    Spacer(minLength: 0)
                    Picker(L("Folder"), selection: Binding(
                        get: { state.folder ?? 0 }, set: { store.send(.selectFolder($0 == 0 ? nil : $0)) },
                    )) {
                        Text(L("Library")).tag(0)
                        ForEach(state.folders) { folder in
                            Text(folder.name).tag(folder.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }
                if state.isFolderReadOnly {
                    Text(L("The server cannot write in this folder. Select a different one.")).role(.detail, .danger)
                }
            }
        }

        var buttons: some View {
            VStack(spacing: Space.small) {
                switch state.phase {
                case .reading: PillButton(title: L("Cancel"), kind: .normal) { store.send(.close) }
                case .ready:
                    if state.problem == nil {
                        PillButton(title: state.failure == nil ? L("Send") : L("Send again")) { store.send(.start) }
                            .disabled(!state.canStart)
                    }
                    PillButton(title: L("Close"), kind: .normal) { store.send(.close) }
                case .sending: PillButton(title: L("Stop the upload"), kind: .normal) { store.send(.stop) }
                case .checking: EmptyView()
                case .done:
                    PillButton(title: L("Open the file")) { store.send(.openUploaded) }
                    if state.sameAs != nil {
                        PillButton(title: L("Open the first file"), kind: .normal) { store.send(.openSame) }
                    }
                    PillButton(title: L("Close"), kind: .normal) { store.send(.close) }
                }
            }
        }
    }
#endif
