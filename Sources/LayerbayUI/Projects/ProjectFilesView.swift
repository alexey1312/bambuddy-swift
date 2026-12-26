#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The files of a project and the folders that hold them.
    struct ProjectFiles: View {
        let project: Project
        let store: ProjectsStore
        let images: ImageLibrary
        @State var limit = 6

        var state: ProjectsState {
            store.state
        }

        var folders: [LibraryFolder] {
            state.plan.folders ?? []
        }

        var body: some View {
            if let files = state.plan.files, !folders.isEmpty || !files.isEmpty || state.rights.connectsFolders {
                VStack(alignment: .leading, spacing: Space.medium) {
                    Text(L("Files")).role(.heading).accessibilityAddTraits(.isHeader)
                    if folders.isEmpty, files.isEmpty {
                        Text(L("Connect a folder of the library, and its files are here.")).role(.detail, .muted)
                    } else if !folders.isEmpty {
                        Text(L("Folders: %1", folders.map(\.name).joined(separator: ", "))).role(.detail, .muted)
                    }
                    if !folders.isEmpty, files.isEmpty {
                        Text(L("The folder is empty")).role(.detail, .muted)
                    }
                    ForEach(files.prefix(limit)) { file in
                        Button { store.send(.openFile(file.id)) } label: { row(file) }
                            .pressable()
                    }
                    if files.count > limit {
                        PillButton(title: L("Show more"), kind: .normal) { limit += 30 }
                    }
                    if state.rights.connectsFolders {
                        PillButton(title: L("Select folders"), icon: .link, kind: .normal) {
                            store.send(.chooseFolder)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        func row(_ file: StoredFile) -> some View {
            HStack(spacing: Space.medium) {
                PrintPicture(file.hasImage ? .file(file.id) : nil, images: images, size: 48)
                VStack(alignment: .leading, spacing: 0) {
                    Text(file.title).role(.label).lines(2).multilineTextAlignment(.leading)
                    Text(Words.list(file.isSliced ? L("Sliced") : L("Not sliced"), printed(file)))
                        .role(.detail, .muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                IconView(.chevron).role(.small, .muted)
            }
            .card(padding: Space.medium)
            .spokenAsOne()
        }

        /// The server counts only good prints.
        func printed(_ file: StoredFile) -> String? {
            let count = state.plan.counts[file.id] ?? 0
            if let goal = project.setGoal {
                return L("Copies: %1 of %2", String(count), String(goal))
            }
            return count > 0 ? L("Copies: %1", String(count)) : nil
        }
    }

    /// All folders of the library. A folder has one project at most.
    struct FolderChoice: View {
        let store: ProjectsStore

        var state: ProjectsState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    Text(L("Folders of the project")).role(.screen).accessibilityAddTraits(.isHeader)
                    if let error = state.shelfError {
                        Banner(text: error.message, tone: .danger) { store.send(.dismissShelfError) }
                    }
                    if let folders = state.folderChoice {
                        if folders.isEmpty {
                            Text(L("The library has no folders.")).role(.body, .muted)
                        }
                        VStack(spacing: Space.small) {
                            ForEach(folders) { folder in
                                ChoiceRow(
                                    title: folder.name, detail: note(folder, folders),
                                    isSelected: folder.projectID == state.opened,
                                ) { store.send(.selectFolder(folder.id)) }
                            }
                        }
                        .disabled(state.busyFolder != nil)
                    } else if state.shelfError == nil {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                    PillButton(title: L("Done"), isBusy: state.busyFolder != nil) { store.send(.closeFolders) }
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 440, height: 560)
            #endif
                .presentationDetents([.medium, .large])
                .confirmationDialog(
                    L("Move the folder “%1” to this project?", state.movedFolder?.name ?? ""),
                    isPresented: question(state.folderToMove != nil) { store.send(.cancelFolder) },
                    titleVisibility: .visible,
                ) {
                    Button(L("Move the folder")) { store.send(.confirmFolder) }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelFolder) }
                } message: {
                    Text(L("It leaves the project “%1”.", state.project(of: state.movedFolder)?.name ?? "—"))
                }
        }

        /// Where the folder is, and which other project has it.
        func note(_ folder: LibraryFolder, _ folders: [LibraryFolder]) -> String? {
            let parent = folders.first { $0.id == folder.parentID }?.name
            let owner = folder.projectID == state.opened ? nil : state.project(of: folder)?.name
            let text = Words.list(parent, owner.map { L("Project: %1", $0) })
            return text.isEmpty ? nil : text
        }
    }

    /// The templates at the end of the list of projects.
    struct ProjectTemplates: View {
        let store: ProjectsStore
        let images: ImageLibrary

        var state: ProjectsState {
            store.state
        }

        var body: some View {
            if !state.templates.isEmpty {
                VStack(alignment: .leading, spacing: Space.medium) {
                    HStack(spacing: Space.medium) {
                        Text(L("Templates")).role(.heading).accessibilityAddTraits(.isHeader)
                        if state.isCopying {
                            ProgressView()
                        }
                    }
                    if let error = state.shelfError, state.opened == nil {
                        Banner(text: error.message, tone: .danger) { store.send(.dismissShelfError) }
                    }
                    ForEach(state.templates) { template in
                        Button { store.send(.chooseTemplate(template.id)) } label: { row(template) }
                            .pressable()
                            .disabled(state.isCopying || !(state.rights.creates || state.rights.deletes))
                    }
                }
                .padding(.top, Space.regular)
                .confirmationDialog(
                    state.chosenTemplate?.templateName ?? "",
                    isPresented: question(state.template != nil) { store.send(.cancelTemplate) },
                    titleVisibility: .visible,
                ) {
                    if state.rights.creates {
                        Button(L("New project from the template")) { store.send(.useTemplate) }
                    }
                    if state.rights.deletes {
                        Button(L("Delete the template"), role: .destructive) { store.send(.deleteTemplate) }
                    }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelTemplate) }
                } message: {
                    Text(L("The new project gets the goals and the parts, but no prints."))
                }
            }
        }

        func row(_ template: Project) -> some View {
            HStack(spacing: Space.medium) {
                ProjectPicture(project: template, images: images, size: 48)
                Text(template.templateName).role(.label).lines(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                IconView(.more).role(.label, .muted)
            }
            .card(padding: Space.medium)
            .spokenAsOne()
        }
    }
#endif
