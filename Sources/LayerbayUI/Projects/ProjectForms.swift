#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import Foundation
    import LayerbayDesign
    import SwiftUI

    /// The form for a new or an old project.
    struct ProjectForm: View {
        let store: ProjectFormStore

        var state: ProjectFormState {
            store.state
        }

        var body: some View {
            ScrollView {
                if let draft = state.draft {
                    VStack(alignment: .leading, spacing: Space.large) {
                        Text(draft.id == nil ? L("New project") : L("Project")).role(.screen)
                            .accessibilityAddTraits(.isHeader)
                        if let error = state.error {
                            Banner(text: error.message, tone: .danger)
                        }
                        InputField(L("Name"), text: draft.name, kind: .text) { change(\.name, $0) }
                        ColorChoice(selected: draft.color) { change(\.color, $0) }
                        goals(draft)
                        day(draft)
                        priority(draft)
                        parent(draft)
                        InputField(L("Notes"), text: draft.notes, kind: .text) { change(\.notes, $0) }
                        InputField(L("Tags"), text: draft.tags, prompt: L("home, gift"), kind: .text) {
                            change(\.tags, $0)
                        }
                        InputField(
                            L("Link"), text: draft.link, prompt: "https://", kind: .url,
                            note: draft.hasWrongLink ? L("Start with https://") : "", isWrong: draft.hasWrongLink,
                        ) { change(\.link, $0) }
                        InputField(L("Budget"), text: draft.budget, kind: .number, isWrong: draft.hasWrongBudget) {
                            change(\.budget, $0)
                        }
                        buttons(draft)
                    }
                    .padding(Space.huge)
                    .readable(480)
                }
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 440, height: 680)
            #endif
                .presentationDetents([.large])
                // A swipe must not remove what the person wrote.
                .interactiveDismissDisabled(state.hasChanges || state.isSaving)
        }

        func goals(_ draft: ProjectDraft) -> some View {
            VStack(alignment: .leading, spacing: Space.small) {
                InputField(L("Parts to print"), text: draft.partGoal, kind: .number) { change(\.partGoal, $0) }
                if state.keepsPartGoal {
                    kept
                }
                InputField(L("Prints to make"), text: draft.printGoal, kind: .number) { change(\.printGoal, $0) }
                if state.keepsPrintGoal {
                    kept
                }
                InputField(L("Copies of each file"), text: draft.setGoal, kind: .number) { change(\.setGoal, $0) }
                if draft.hasWrongGoal {
                    Text(L("Write a complete number above zero.")).role(.detail, .danger)
                } else {
                    Text(L("The progress of the project comes from one of these goals.")).role(.detail, .muted)
                }
            }
        }

        var kept: some View {
            Text(L("The server keeps a goal. Set a new number.")).role(.detail, .warning)
        }

        @ViewBuilder func day(_ draft: ProjectDraft) -> some View {
            if let date = ProjectDay.date(draft.dueDay) {
                VStack(alignment: .leading, spacing: 0) {
                    DatePicker(
                        selection: Binding(get: { date }, set: { change(\.dueDay, ProjectDay.text($0)) }),
                        displayedComponents: .date,
                    ) { Text(L("Ready until")).role(.label) }
                        .environment(\.locale, Texts.locale)
                        .frame(minHeight: Target.height)
                    QuietButton(L("Remove the date")) { change(\.dueDay, nil) }
                }
            } else {
                PillButton(title: L("Add a date"), icon: .clock, kind: .normal) {
                    change(\.dueDay, ProjectDay.text(Date().addingTimeInterval(7 * 86400)))
                }
            }
        }

        func priority(_ draft: ProjectDraft) -> some View {
            AdaptiveRow(spacing: Space.medium) {
                Text(L("Priority")).role(.label)
                Spacer(minLength: 0)
                Picker(L("Priority"), selection: Binding(
                    get: { draft.priority }, set: { change(\.priority, $0) },
                )) {
                    ForEach(Project.Priority.allCases, id: \.self) { priority in
                        Text(priority.word).tag(priority)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
            }
            .frame(minHeight: Target.height)
        }

        @ViewBuilder func parent(_ draft: ProjectDraft) -> some View {
            if !state.parents.isEmpty {
                AdaptiveRow(spacing: Space.medium) {
                    Text(L("Part of")).role(.label)
                    Spacer(minLength: 0)
                    Picker(L("Part of"), selection: Binding(
                        get: { draft.parentID ?? 0 }, set: { change(\.parentID, $0 == 0 ? nil : $0) },
                    )) {
                        Text(L("No project")).tag(0)
                        ForEach(state.parents) { project in
                            Text(project.name).tag(project.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                }
                .frame(minHeight: Target.height)
            }
        }

        func buttons(_ draft: ProjectDraft) -> some View {
            VStack(spacing: Space.medium) {
                PillButton(title: L("Save"), icon: .check, isBusy: state.isSaving) { store.send(.save) }
                    .disabled(!state.canSave)
                if state.canDelete {
                    PillButton(title: L("Delete the project"), kind: .danger) { store.send(.requestDelete) }
                        .disabled(state.isSaving)
                        .confirmationDialog(
                            L("Delete “%1”?", draft.name),
                            isPresented: question(state.asksDelete) { store.send(.cancelDelete) },
                            titleVisibility: .visible,
                        ) {
                            if state.status != .archived {
                                Button(L("Move to the archive")) { store.send(.archive) }
                            }
                            Button(L("Delete the project"), role: .destructive) { store.send(.confirmDelete) }
                            Button(L("Cancel"), role: .cancel) { store.send(.cancelDelete) }
                        } message: {
                            Text(L("The prints and the files stay. The list of parts goes away."))
                        }
                }
                PillButton(title: L("Cancel"), kind: .normal) { store.send(.closeForm) }
                    .disabled(state.isSaving)
                    .confirmationDialog(
                        L("Close the form without your changes?"),
                        isPresented: question(state.asksDiscard) { store.send(.keepChanges) },
                        titleVisibility: .visible,
                    ) {
                        Button(L("Discard the changes"), role: .destructive) { store.send(.discardChanges) }
                        Button(L("Continue editing"), role: .cancel) { store.send(.keepChanges) }
                    }
            }
        }

        func change<Value>(_ path: WritableKeyPath<ProjectDraft, Value>, _ value: Value) {
            guard var draft = state.draft else { return }
            draft[keyPath: path] = value
            store.send(.edit(draft))
        }
    }

    /// The form for a thing to get.
    struct PartForm: View {
        let store: ProjectsStore

        var state: ProjectsState {
            store.state
        }

        var body: some View {
            ScrollView {
                if let draft = state.part {
                    VStack(alignment: .leading, spacing: Space.large) {
                        Text(draft.id == nil ? L("New part") : L("Part")).role(.screen)
                            .accessibilityAddTraits(.isHeader)
                        if let error = state.partError {
                            Banner(text: error.message, tone: .danger)
                        }
                        InputField(L("Name"), text: draft.name, prompt: L("M3 × 12 screw"), kind: .text) {
                            change(\.name, $0)
                        }
                        needed(draft)
                        InputField(
                            L("Price of one piece"), text: draft.price, kind: .number, isWrong: draft.hasWrongPrice,
                        ) { change(\.price, $0) }
                        InputField(
                            L("Link"), text: draft.link, prompt: "https://", kind: .url,
                            note: draft.hasWrongLink ? L("Start with https://") : "", isWrong: draft.hasWrongLink,
                        ) { change(\.link, $0) }
                        InputField(L("Note"), text: draft.note, kind: .text) { change(\.note, $0) }
                        buttons(draft)
                    }
                    .padding(Space.huge)
                    .readable(480)
                }
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 420, height: 560)
            #endif
                .presentationDetents([.large])
                .interactiveDismissDisabled(state.part != state.originalPart)
        }

        func needed(_ draft: PartDraft) -> some View {
            HStack(spacing: Space.small) {
                Text(L("Necessary number")).role(.label)
                Spacer(minLength: 0)
                RoundButton(.minus, L("Less")) { change(\.needed, max(draft.needed - 1, 1)) }
                    .disabled(draft.needed <= 1)
                Text(String(draft.needed)).role(.label).steadyDigits().frame(minWidth: 36)
                RoundButton(.plus, L("More")) { change(\.needed, draft.needed + 1) }
            }
        }

        func buttons(_ draft: PartDraft) -> some View {
            VStack(spacing: Space.medium) {
                PillButton(title: L("Save"), icon: .check, isBusy: state.isSavingPart) { store.send(.savePart) }
                    .disabled(!draft.isComplete || state.isSavingPart)
                if draft.id != nil {
                    PillButton(title: L("Delete the part"), kind: .danger) { store.send(.requestDeletePart) }
                        .disabled(state.isSavingPart)
                        .confirmationDialog(
                            L("Delete “%1”?", draft.name),
                            isPresented: question(state.asksDeletePart) { store.send(.cancelDeletePart) },
                            titleVisibility: .visible,
                        ) {
                            Button(L("Delete the part"), role: .destructive) { store.send(.confirmDeletePart) }
                            Button(L("Cancel"), role: .cancel) { store.send(.cancelDeletePart) }
                        }
                }
                PillButton(title: L("Cancel"), kind: .normal) { store.send(.closePart) }
                    .disabled(state.isSavingPart)
            }
        }

        func change<Value>(_ path: WritableKeyPath<PartDraft, Value>, _ value: Value) {
            guard var draft = state.part else { return }
            draft[keyPath: path] = value
            store.send(.changePartForm(draft))
        }
    }

    /// Puts a print of the history in a project.
    struct PrintProjectSheet: View {
        let store: PrintProjectStore

        var state: PrintProjectState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.regular) {
                    Text(L("Project of “%1”", state.name)).role(.heading)
                        .accessibilityAddTraits(.isHeader)
                    if let error = state.error {
                        Banner(text: error.message, tone: .danger)
                    }
                    if state.isRefused {
                        Banner(text: L("This account cannot change this print."), tone: .danger)
                    }
                    if !state.canChange {
                        Banner(text: L(
                            "This sign-in cannot change projects. An API key needs the permission “Manage Projects”.",
                        ))
                    }
                    if let projects = state.projects {
                        if projects.isEmpty {
                            Text(L("There is no active project. Make one in “Models”.")).role(.detail, .muted)
                        }
                        ForEach(projects) { project in
                            ChoiceRow(
                                title: project.name, detail: project.progressText,
                                isSelected: state.print?.projectID == project.id,
                            ) { store.send(.select(project.id)) }
                                .disabled(!state.canChange || state.isSending)
                        }
                    } else if state.error == nil {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                    if state.print?.projectID != nil, state.canChange {
                        PillButton(title: L("Remove from the project"), kind: .danger, isBusy: state.isSending) {
                            store.send(.removeFromProject)
                        }
                    }
                    PillButton(title: L("Close"), kind: .normal) { store.send(.close) }
                }
                .padding(Space.huge)
                .readable(480)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 420, height: 480)
            #endif
                .presentationDetents([.medium, .large])
                .confirmationDialog(
                    L("The print is in “%1” now. Move it?", state.print?.projectName ?? ""),
                    isPresented: question(state.moveTo != nil) { store.send(.cancelMove) },
                    titleVisibility: .visible,
                ) {
                    Button(L("Move the print")) { store.send(.confirmMove) }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelMove) }
                }
        }
    }
#endif
