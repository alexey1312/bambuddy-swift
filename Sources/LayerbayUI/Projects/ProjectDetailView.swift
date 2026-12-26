#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import Foundation
    import LayerbayDesign
    import SwiftUI

    /// One project: what is printed, what to get, and its prints.
    struct ProjectDetailView: View {
        let project: Project
        let main: MainModel
        let store: ProjectsStore
        var places: ScrollPlaces?
        @State var picksPhoto = false

        var state: ProjectsState {
            store.state
        }

        var transfer: ProjectTransferStore {
            Store.of(main.projectTransfer)
        }

        var body: some View {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.large) {
                    // On Android, each empty view of a lazy stack takes one distance.
                    VStack(alignment: .leading, spacing: Space.large) {
                        head
                        notices
                        printed
                        children
                        queue
                    }
                    ProjectFiles(project: project, store: store, images: main.images)
                    parts
                    costs
                    if let notes = project.notes {
                        block(L("Notes")) { Text(notes).role(.body) }
                    }
                    prints
                    events
                }
                .column()
            }
            .keepsScroll("project", in: places)
            .background(Color.app(.group))
            .navigationTitle(project.name)
            #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
            #endif
                .toolbar {
                    if state.rights.changes, state.project != nil {
                        ToolbarItem(placement: .primaryAction) {
                            Button(L("Edit")) { store.send(.editProject) }
                        }
                    }
                    if state.project != nil {
                        ToolbarItem(placement: .primaryAction) { more }
                    }
                }
                .sheet(isPresented: Binding(
                    get: { state.part != nil }, set: { if !$0 { store.send(.closePart) } },
                )) {
                    PartForm(store: store)
                }
                .sheet(isPresented: Binding(
                    get: { state.isChoosingFolder }, set: { if !$0 { store.send(.closeFolders) } },
                )) {
                    FolderChoice(store: store)
                }
                .modifier(ProjectPhotoPicker(project: project.id, store: transfer, picks: $picksPhoto))
        }

        var more: some View {
            Menu {
                if state.rights.changes {
                    Button(project.image == nil ? L("Add a picture") : L("Change the picture")) { picksPhoto = true }
                    if project.image != nil {
                        Button(L("Remove the picture")) { transfer.send(.removePicture(project: project.id)) }
                    }
                }
                if state.rights.creates {
                    Button(L("Make a template")) { store.send(.makeTemplate) }
                }
                Button(L("Export")) { transfer.send(.requestExport(project)) }
            } label: { Icon.more.bar }
                .accessibilityLabel(Text(L("More actions")))
        }

        @ViewBuilder var notices: some View {
            if let error = state.error {
                Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
            }
            if state.project != nil, !state.rights.changes {
                Banner(text: L(
                    "This sign-in cannot change projects. An API key needs the permission “Manage Projects”.",
                ))
            }
            if transfer.state.isSendingPicture || state.isCopying {
                ProgressView().frame(maxWidth: .infinity)
            }
            if transfer.state.isPictureUnreadable {
                Banner(text: L("The app cannot read this picture. Select a different one."), tone: .danger) {
                    transfer.send(.dismissPictureError)
                }
            } else if let error = transfer.state.pictureError {
                Banner(text: error.message, tone: .danger) { transfer.send(.dismissPictureError) }
            }
            if state.hasNewTemplate {
                Banner(text: L("The template is at the end of the list of projects."), tone: .active)
            }
        }

        var head: some View {
            HStack(alignment: .top, spacing: Space.regular) {
                ProjectPicture(project: project, images: main.images, size: 88)
                VStack(alignment: .leading, spacing: Space.small) {
                    Text(project.name).role(.value).accessibilityAddTraits(.isHeader)
                    if !facts.isEmpty {
                        Text(facts).role(.detail, ProjectDay.isLate(project) ? .danger : .muted)
                    }
                    parentLink
                    if !project.tags.isEmpty {
                        Text(project.tags.map { "#" + $0 }.joined(separator: " ")).role(.detail, .muted)
                    }
                    if let page = project.page {
                        WebPageLink(page: page)
                    }
                }
                Spacer(minLength: 0)
            }
        }

        var facts: String {
            Words.list(
                project.status == .active ? nil : project.status.word,
                ProjectDay.date(project.dueDay).map { L("until %1", Words.day($0)) },
                project.priority == .normal ? nil : L("Priority: %1", project.priority.word),
            )
        }

        func block(_ title: String, @ViewBuilder content: () -> some View) -> some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                Text(title).role(.heading).accessibilityAddTraits(.isHeader)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        var printed: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                AdaptiveRow(spacing: Space.medium) {
                    Text(L("Printed")).role(.heading).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    Text(project.progressText).role(.label).steadyDigits()
                }
                if let part = project.part {
                    ProjectBar(part: part)
                }
                if project.failed > 0 {
                    Text(L("Failed prints: %1", String(project.failed))).role(.detail, .muted)
                }
                if state.rights.changes, state.project != nil {
                    status
                }
            }
            .card(padding: Space.regular)
        }

        @ViewBuilder var status: some View {
            if project.status == .active {
                PillButton(title: L("Complete the project"), icon: .check, kind: .normal) {
                    store.send(.setStatus(.completed))
                }
            } else {
                PillButton(title: L("Open the project again"), kind: .normal) { store.send(.setStatus(.active)) }
            }
        }

        // MARK: Parts

        var parts: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                AdaptiveRow(spacing: Space.medium) {
                    Text(L("Parts to get")).role(.heading).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if let parts = state.parts, !parts.isEmpty {
                        Text(L("%1 of %2", String(parts.filter(\.isComplete).count), String(parts.count)))
                            .role(.label, .muted).steadyDigits()
                    }
                }
                if let parts = state.parts {
                    if parts.isEmpty {
                        Text(L("Screws, magnets and other things that you do not print.")).role(.detail, .muted)
                    }
                    ForEach(parts) { part in
                        PartRow(part: part, canChange: state.rights.changes, store: store)
                    }
                    if state.rights.changes {
                        PillButton(title: L("Add a part"), icon: .plus, kind: .normal) { store.send(.addPart) }
                    }
                } else if state.error == nil {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
        }

        // MARK: Prints

        var prints: some View {
            block(L("Prints of the project")) {
                if state.hasPrints, state.prints.isEmpty, !state.hidesPrints {
                    Text(L("Open a print in the history and put it in this project.")).role(.detail, .muted)
                }
                ForEach(state.prints) { print in
                    Button { store.send(.openPrint(print.id)) } label: { row(print) }
                        .pressable()
                }
                if state.isLoadingPrints || (!state.hasPrints && state.error == nil) {
                    ProgressView().frame(maxWidth: .infinity)
                } else if state.hasMorePrints {
                    PillButton(title: L("Show more"), kind: .normal) { store.send(.showMorePrints) }
                }
                if state.hidesPrints {
                    Text(L("This account does not see all prints of the project.")).role(.detail, .muted)
                }
            }
        }

        func row(_ print: ArchivedPrint) -> some View {
            HStack(spacing: Space.medium) {
                PrintPicture(.archive(print.id), images: main.images, size: 48)
                VStack(alignment: .leading, spacing: 0) {
                    Text(print.name).role(.label).lines(2).multilineTextAlignment(.leading)
                    if let date = print.completedAt {
                        Text(Words.day(date)).role(.detail, .muted)
                    }
                    if print.result != .completed {
                        StatusLabel(word: print.result.word, tone: print.result.tone)
                    }
                }
                Spacer(minLength: 0)
                IconView(.chevron).role(.small, .muted)
            }
            .card(padding: Space.medium)
            .spokenAsOne()
        }
    }

    /// Shows the host first: a person sees where the link goes.
    struct WebPageLink: View {
        let page: URL

        var body: some View {
            Link(destination: page) {
                HStack(spacing: Space.tiny) {
                    IconView(.outside).role(.detail, .accent)
                    Text(page.host() ?? "").role(.detail, .accent).lines(1)
                }
                .frame(minHeight: Target.height)
                .wholeArea()
            }
        }
    }

    struct PartRow: View {
        let part: ProjectPart
        let canChange: Bool
        let store: ProjectsStore

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                AdaptiveRow(spacing: Space.medium) {
                    name
                    Spacer(minLength: 0)
                    count
                }
                if let page = part.page {
                    WebPageLink(page: page)
                }
            }
            .card(padding: Space.medium)
        }

        @ViewBuilder var name: some View {
            if canChange {
                Button { store.send(.editPart(part.id)) } label: { label.wholeArea() }
                    .pressable()
                    .spokenHint(L("Opens the form of this part"))
            } else {
                label
            }
        }

        var label: some View {
            HStack(spacing: Space.small) {
                if part.isComplete {
                    IconView(.check).role(.label, .accent).accessibilityLabel(Text(L("Complete")))
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(part.name).role(.label).multilineTextAlignment(.leading)
                    if let note = part.note {
                        Text(note).role(.detail, .muted).multilineTextAlignment(.leading)
                    }
                }
            }
            .frame(minHeight: Target.height)
        }

        var count: some View {
            HStack(spacing: Space.tiny) {
                if canChange {
                    step(.minus, L("One less: %1", part.name), -1).disabled(part.acquired == 0)
                        .opacity(part.acquired == 0 ? 0.3 : 1)
                }
                if canChange, !part.isComplete {
                    // A tap on the number means that all pieces are there.
                    Button { store.send(.completePart(part.id)) } label: { number }
                        .pressable()
                        .spokenHint(L("Marks all pieces as there"))
                } else {
                    number
                }
                if canChange {
                    step(.plus, L("One more: %1", part.name), 1)
                }
            }
        }

        var number: some View {
            Text("\(part.acquired) / \(part.needed)")
                .role(.label, part.isComplete ? .accent : .text).steadyDigits()
                .frame(minWidth: 64, minHeight: Target.height).wholeArea()
                .accessibilityLabel(Text(L("%1 of %2", String(part.acquired), String(part.needed))))
        }

        func step(_ icon: Icon, _ name: String, _ number: Int) -> some View {
            RoundButton(icon, name) { store.send(.changePart(part.id, by: number)) }
        }
    }
#endif
