#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// All models: the files on the server and the site with new ones.
    struct ModelsView: View {
        let main: MainModel
        /// The layout before the first measurement.
        let startsWide: Bool
        let store: LibraryStore
        let importStore: ImportStore
        let mainStore: MainStore
        let projects: ProjectsStore
        let projectForm: ProjectFormStore
        #if os(Android)
            let zoom = ZoomSpace()
        #else
            @Namespace var zoom
        #endif

        init(main: MainModel, isWide: Bool) {
            self.main = main
            startsWide = isWide
            store = Store.of(main.library)
            importStore = Store.of(main.importer)
            projects = Store.of(main.projects)
            projectForm = Store.of(main.projectForm)
            mainStore = Store.of(main)
        }

        @State var shape: WindowShape?
        @State var places = ScrollPlaces()
        @State var picksProject = false

        var isWide: Bool {
            shape?.isWide ?? startsWide
        }

        var state: LibraryState {
            store.state
        }

        var body: some View {
            NavigationStack(path: Binding(
                get: { isWide ? [] : opened.map { [$0] } ?? [] },
                set: { if $0.isEmpty, !isWide { closeDetail() } },
            )) {
                VStack(spacing: 0) {
                    pages
                    if mainStore.state.modelsPage == .makerWorld {
                        MakerWorldView(main: main)
                    } else if shape?.sides != nil {
                        WindowReader { shape in
                            HStack(spacing: 0) {
                                if opened != nil, let sides = shape.sides {
                                    library.frame(width: sides.first)
                                    Color.app(.group).frame(width: sides.gap)
                                    detail.frame(maxWidth: .infinity)
                                } else {
                                    library
                                }
                            }
                        }
                    } else if isWide {
                        HStack(spacing: 0) {
                            library
                            if opened != nil {
                                Divider()
                                detail.frame(width: 380)
                            }
                        }
                    } else {
                        library
                    }
                }
                .section(.models, mainStore)
                .uploads(main, isShown: mainStore.state.modelsPage == .library)
                .toolbar {
                    if showsProjects, projects.state.rights.creates {
                        ToolbarItem(placement: .primaryAction) {
                            Menu {
                                Button(L("New project")) { projects.send(.newProject) }
                                Button(L("Import from a file")) { picksProject = true }
                            } label: { Icon.plus.bar }
                                .accessibilityLabel(Text(L("Add a project")))
                        }
                    }
                }
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .navigationDestination(for: Int.self) { id in
                    // Next to the list, the title is the name of the section.
                    detail.navigationTitle(detailTitle).zoomTarget(id, in: zoom)
                }
            }
            .readsWindow { shape = $0 }
            .onChange(of: state.opened) { places.offsets["file"] = nil }
            .onChange(of: projects.state.opened) { places.offsets["project"] = nil }
            .onChange(of: state.folder) { places.offsets["library"] = nil }
            #if os(iOS) || os(macOS)
                // A fold makes the page again and would close its dialogs.
                .background {
                    if let file = state.openedFile {
                        Color.clear.modifier(FileDialogs(file: file, store: store)).id(file.id)
                    }
                }
            #endif
                .sheet(isPresented: Binding(
                    get: { importStore.state.isOpen }, set: { if !$0 { importStore.send(.close) } },
                )) {
                    ImportView(
                        store: importStore, images: main.images, start: Store.of(main.printStart),
                        layers: Store.of(main.layers),
                    )
                }
                .sheet(isPresented: Binding(
                    get: { projectForm.state.draft != nil }, set: { if !$0 { projectForm.send(.closeForm) } },
                )) {
                    ProjectForm(store: projectForm)
                }
                .startsPrints(Store.of(main.printStart), .library, images: main.images)
                .showsLayers(Store.of(main.layers), .library)
                .modifier(ProjectTransfers(main: main, picks: $picksProject))
        }

        var showsProjects: Bool {
            mainStore.state.modelsPage == .projects
        }

        /// The file or the project that has its own page.
        var opened: Int? {
            showsProjects ? projects.state.opened : state.opened
        }

        var detailTitle: String {
            (showsProjects ? projects.state.openedProject?.name : state.openedFile?.title) ?? ""
        }

        func closeDetail() {
            if showsProjects {
                projects.send(.close)
            } else {
                store.send(.closeFile)
            }
        }

        var pages: some View {
            Picker(L("Models"), selection: Binding(
                get: { mainStore.state.modelsPage }, set: { mainStore.send(.selectModelsPage($0)) },
            )) {
                ForEach(ModelsPage.allCases) { page in
                    Text(page.word).tag(page)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, Space.regular)
            .padding(.vertical, Space.small)
            .readable(480)
        }

        @ViewBuilder var library: some View {
            if showsProjects {
                ProjectsView(main: main, isWide: isWide, zoom: zoom, places: places)
            } else {
                LibraryView(main: main, isWide: isWide, zoom: zoom, places: places)
            }
        }

        @ViewBuilder var detail: some View {
            if showsProjects {
                if let project = projects.state.openedProject {
                    ProjectDetailView(project: project, main: main, store: projects, places: places).id(project.id)
                } else {
                    Color.app(.base)
                }
            } else if let file = state.openedFile {
                FileDetailView(file: file, store: store, images: main.images, places: places).id(file.id)
            } else {
                Color.app(.base)
            }
        }
    }

    /// The folders are bins with models. The files are on the shelf below them.
    struct LibraryView: View {
        let main: MainModel
        let isWide: Bool
        let zoom: ZoomSpace
        let places: ScrollPlaces
        let store: LibraryStore
        let mainStore: MainStore
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        #if !os(Android)
            @Environment(\.dynamicTypeSize) var textSize
        #endif

        init(main: MainModel, isWide: Bool, zoom: ZoomSpace, places: ScrollPlaces) {
            self.places = places
            self.main = main
            self.isWide = isWide
            self.zoom = zoom
            store = Store.of(main.library)
            mainStore = Store.of(main)
        }

        var state: LibraryState {
            store.state
        }

        var isLargeText: Bool {
            #if os(Android)
                AndroidText.isLarge
            #else
                textSize.isAccessibilitySize
            #endif
        }

        var body: some View {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.regular) {
                    ConnectionNotes(store: mainStore)
                    if let error = state.removalError ?? (state.opened == nil ? state.error : nil) {
                        Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                    }
                    if state.activeQuery == nil, let folder = state.openedFolder {
                        way(folder)
                    }
                    if !state.hasLoaded {
                        if state.error == nil {
                            ProgressView().frame(maxWidth: .infinity).padding(Space.section)
                        }
                    } else if state.folders.isEmpty, state.files.isEmpty {
                        empty
                    }
                    if !state.folders.isEmpty {
                        cellGrid(
                            state.folders, minimum: isLargeText ? 300 : 150, spacing: Space.medium,
                            androidColumns: isLargeText ? 1 : 2,
                        ) { folder in
                            FolderBin(folder: folder, files: state.preview(of: folder), images: main.images) {
                                store.send(.openFolder(folder.id))
                            }
                        }
                    }
                    if !state.files.isEmpty {
                        files
                    }
                }
                .padding(Space.regular)
                .readable(1000)
                .animation(reduceMotion ? nil : .snappy(duration: Motion.change), value: state.folder)
            }
            .keepsScroll("library", in: places)
            .refreshable { store.send(.refresh) }
            .searchable(
                text: Binding(get: { state.query }, set: { store.send(.search($0)) }),
                prompt: Text(L("Search the library")),
            )
        }

        @ViewBuilder var files: some View {
            cellGrid(
                Array(state.files.prefix(state.limit)), minimum: isLargeText ? 300 : 150, spacing: Space.medium,
                androidColumns: isLargeText ? 1 : 2,
            ) { file in
                Button { store.send(.openFile(file.id)) } label: {
                    FileCard(file: file, images: main.images, isSelected: isWide && state.opened == file.id)
                        .zoomSource(file.id, in: zoom)
                }
                .pressable()
                #if os(iOS) || os(macOS)
                    .shows(file.isSliced ? .model(file.id) : nil)
                #endif
            }
            if state.files.count > state.limit {
                PillButton(title: L("Show more"), kind: .normal) { store.send(.showMore) }
            }
        }

        func way(_ folder: LibraryFolder) -> some View {
            Button { store.send(.closeFolder) } label: {
                HStack(spacing: Space.small) {
                    IconView(.back).role(.label, .accent)
                    Text(folder.name).role(.heading).lines(1)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: Target.height)
                .background(Color.app(.group))
            }
            .pressable()
            .accessibilityLabel(Text(L("Back from %1", folder.name)))
        }

        var empty: some View {
            EmptyNote(
                icon: .models,
                title: state.activeQuery != nil ? L("No files") : state.folder != nil
                    ? L("The folder is empty") : L("The library is empty"),
                text: state.activeQuery != nil
                    ? L("Nothing matches this search.") :
                    L("Save a model from MakerWorld, or add a file with the plus."),
                button: state.activeQuery == nil && state.folder == nil ? L("Open MakerWorld") : nil,
            ) { mainStore.send(.selectModelsPage(.makerWorld)) }
        }
    }

    struct FolderBin: View {
        let folder: LibraryFolder
        let files: [StoredFile]
        let images: ImageLibrary
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                VStack(alignment: .leading, spacing: Space.small) {
                    Bin(
                        items: files.map { BinItem(id: String($0.id), picture: .file($0.id)) }, images: images,
                        size: 60, limit: 3,
                    )
                    HStack(spacing: Space.tiny) {
                        Text(folder.name).role(.label).lines(1)
                        Spacer(minLength: 0)
                        if folder.fileCount > 0 {
                            Text(String(folder.fileCount)).role(.detail, .muted).steadyDigits()
                        }
                    }
                }
                .card(padding: Space.medium)
                .spokenAsOne()
            }
            .pressable()
        }
    }

    struct FileCard: View {
        let file: StoredFile
        let images: ImageLibrary
        let isSelected: Bool

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                PrintPicture(file.hasImage ? .file(file.id) : nil, images: images, size: 116)
                    .frame(maxWidth: .infinity)
                Text(file.title).role(.label).lines(1)
                if file.isSliced {
                    HStack(spacing: Space.tiny) {
                        IconView(.check).role(.small, .accent)
                        Text(file.seconds.map { Words.duration(seconds: $0) } ?? L("Sliced"))
                            .role(.small, .muted).lines(1)
                    }
                    .accessibilityLabel(Text(Words.list(
                        L("Sliced"), file.seconds.map { Words.duration(seconds: $0) },
                    )))
                } else {
                    Text(Words.list(file.kind, L("Not sliced"))).role(.small, .muted).lines(1)
                }
            }
            .card(padding: Space.medium)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card).selectionStroke(isSelected)
            }
            .spokenAsOne()
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    struct FileDetailView: View {
        let file: StoredFile
        let store: LibraryStore
        let images: ImageLibrary
        var places: ScrollPlaces?

        var state: LibraryState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    PrintPicture(file.hasImage ? .file(file.id) : nil, images: images, part: 1, size: 240)
                        .frame(maxWidth: .infinity)
                        .padding(Space.regular)
                        .background(Color.app(.group))
                        .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                    VStack(alignment: .leading, spacing: Space.tiny) {
                        Text(file.title).role(.value).accessibilityAddTraits(.isHeader)
                        Text(file.isSliced ? L("Sliced") : L("Not sliced")).role(.detail, .muted)
                    }
                    if let error = state.error {
                        Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                    }
                    if let printer = state.sentTo {
                        Banner(text: L("The print is in the queue of %1.", printer), tone: .active)
                    }
                    if file.isSliced {
                        PillButton(title: L("Print"), icon: .play) { store.send(.requestQueue) }
                            .disabled(state.printers.isEmpty)
                        if LayersScreen.isAvailable {
                            PillButton(title: L("View layers"), icon: .layers, kind: .normal) {
                                store.send(.openLayers)
                            }
                        }
                    } else if file.canSlice {
                        PillButton(title: L("Slice"), icon: .slice) { store.send(.slice) }
                    }
                    facts
                    if !file.isExternal {
                        PillButton(title: L("Move to the trash"), kind: .danger, isBusy: state.isRemoving) {
                            store.send(.requestRemoval)
                        }
                        .disabled(state.isRemoving)
                    }
                }
                .column()
            }
            .keepsScroll("file", in: places)
            .background(Color.app(.base))
            #if os(iOS) || os(macOS)
                .shows(file.isSliced ? .model(file.id) : nil)
            #endif
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            #if os(Android)
            .modifier(FileDialogs(file: file, store: store))
            #endif
        }

        var facts: some View {
            VStack(spacing: 0) {
                FactRow(name: L("File type"), value: file.kind)
                if file.bytes > 0 {
                    FactRow(name: L("Size"), value: Words.size(file.bytes))
                }
                if let model = file.printerModel {
                    FactRow(name: L("Printer"), value: model)
                }
                if let seconds = file.seconds {
                    FactRow(name: L("Print time"), value: Words.duration(seconds: seconds))
                }
                if let grams = file.grams {
                    FactRow(name: L("Weight"), value: Words.grams(grams))
                }
                if let date = file.date {
                    FactRow(name: L("Date"), value: Words.moment(date))
                }
                if file.printCount > 0 {
                    FactRow(name: L("Prints"), value: String(file.printCount))
                }
            }
        }
    }

    /// The questions about a file of the library.
    struct FileDialogs: ViewModifier {
        let file: StoredFile
        let store: LibraryStore

        var state: LibraryState {
            store.state
        }

        func body(content: Content) -> some View {
            content
                .confirmationDialog(
                    L("Move “%1” to the trash?", file.title),
                    isPresented: question(state.asksRemoval) { store.send(.cancelRemoval) },
                    titleVisibility: .visible,
                ) {
                    Button(L("Move to the trash"), role: .destructive) { store.send(.confirmRemoval) }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelRemoval) }
                } message: {
                    Text(L("You can restore the file in Bambuddy."))
                }
        }
    }
#endif
