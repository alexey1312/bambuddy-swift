#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The form for one spool. The spool above the fields changes with them.
    struct SpoolForm: View {
        static let colors = [
            "FFFFFF", "9AA1A8", "24282D", "DD5057", "FF853D", "F3CA45", "6CBF4B", "22B69E", "4281DC", "7A5AC8",
            "E88BB5", "8A5A3C",
        ]

        let store: FilamentStore
        let slots: SlotStore
        #if !os(Android)
            @Environment(\.dynamicTypeSize) var textSize
        #endif

        /// Large text needs wide cells.
        var isLargeText: Bool {
            #if os(Android)
                AndroidText.isLarge
            #else
                textSize.isAccessibilitySize
            #endif
        }

        var state: FilamentState {
            store.state
        }

        var body: some View {
            ScrollView {
                if let draft = state.draft {
                    VStack(alignment: .leading, spacing: Space.large) {
                        Text(draft.id == nil ? L("New spool") : L("Spool")).role(.screen)
                            .accessibilityAddTraits(.isHeader)
                        if let error = state.error {
                            Banner(text: error.message, tone: .danger)
                        }
                        preview(draft)
                        if let id = draft.id {
                            SpoolPlace(spool: id, store: slots)
                        }
                        rest(draft)
                        materials(draft)
                        colors(draft)
                        InputField(L("Name of the color"), text: draft.colorName, kind: .text) {
                            change(\.colorName, $0)
                        }
                        InputField(L("Brand"), text: draft.brand, kind: .text) { change(\.brand, $0) }
                        InputField(L("Place"), text: draft.place, kind: .text) { change(\.place, $0) }
                        InputField(L("Price of 1 kg"), text: draft.price, kind: .number) { change(\.price, $0) }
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
                .interactiveDismissDisabled(state.hasChanges)
        }

        func preview(_ draft: SpoolDraft) -> some View {
            HStack(spacing: Space.large) {
                SpoolRing(color: draft.color, part: draft.part, size: 128)
                VStack(alignment: .leading, spacing: 0) {
                    Text(Words.grams(Double(draft.remainingGrams))).role(.screen).rollingDigits(draft.remainingGrams)
                    Text(L("of %1", Words.grams(Double(draft.labelGrams)))).role(.detail, .muted)
                }
                Spacer(minLength: 0)
            }
            .spokenAsOne()
        }

        func rest(_ draft: SpoolDraft) -> some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Filament left")).role(.label)
                StepSlider(
                    value: Double(draft.remainingGrams),
                    range: 0 ... Double(max(draft.labelGrams, 10)),
                    step: 10,
                ) { change(\.remainingGrams, Int($0)) }
                    .accessibilityLabel(Text(L("Filament left")))
                    .accessibilityValue(Text(Words.grams(Double(draft.remainingGrams))))
                Picker(L("Size of the spool"), selection: Binding(
                    get: { draft.labelGrams }, set: { change(\.labelGrams, $0) },
                )) {
                    ForEach(weights(draft), id: \.self) { weight in
                        Text(Words.grams(Double(weight))).tag(weight)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }

        /// A spool of the server can have a different size.
        func weights(_ draft: SpoolDraft) -> [Int] {
            SpoolDraft.weights.contains(draft.labelGrams)
                ? SpoolDraft.weights : (SpoolDraft.weights + [draft.labelGrams]).sorted()
        }

        func materials(_ draft: SpoolDraft) -> some View {
            let known = SpoolDraft.materials
            let names = known.contains(draft.material) ? known : [draft.material] + known
            return VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Material")).role(.label)
                cellGrid(
                    names.map(Name.init), minimum: isLargeText ? 140 : 76, spacing: Space.small,
                    androidColumns: isLargeText ? 2 : 4,
                ) { name in
                    let isSelected = name.id == draft.material
                    Button { change(\.material, name.id) } label: {
                        Text(name.id).role(.label, isSelected ? .accent : .text).lines(1)
                            .frame(maxWidth: .infinity, minHeight: Target.height)
                            .background(Color.app(isSelected ? .tint : .group))
                            .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                            .overlay { RoundedRectangle(cornerRadius: Radius.medium).selectionStroke(isSelected) }
                    }
                    .pressable()
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }

        static func word(_ color: String) -> String {
            switch color {
            case "FFFFFF": L("White")
            case "9AA1A8": L("Gray")
            case "24282D": L("Black")
            case "DD5057": L("Red")
            case "FF853D": L("Orange")
            case "F3CA45": L("Yellow")
            case "6CBF4B": L("Green")
            case "22B69E": L("Teal")
            case "4281DC": L("Blue")
            case "7A5AC8": L("Purple")
            case "E88BB5": L("Pink")
            case "8A5A3C": L("Brown")
            default: L("The color of this spool")
            }
        }

        struct Name: Identifiable {
            let id: String
        }

        func colors(_ draft: SpoolDraft) -> some View {
            let names = Self.colors.contains(draft.color) ? Self.colors : [draft.color] + Self.colors
            return VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Color")).role(.label)
                cellGrid(
                    names.map(Name.init),
                    minimum: Target.height,
                    spacing: Space.small,
                    androidColumns: 6,
                ) { name in
                    let isSelected = name.id == draft.color
                    Button { change(\.color, name.id) } label: {
                        Circle().fill(Color(filament: name.id)).frame(width: 36, height: 36)
                            .overlay { Circle().stroke(Color.app(.muted), lineWidth: 1).frame(width: 36, height: 36) }
                            .frame(width: Target.height, height: Target.height)
                            .overlay { Circle().stroke(Color.app(isSelected ? .accent : .base), lineWidth: 3) }
                    }
                    .pressable()
                    .accessibilityLabel(Text(Self.word(name.id)))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }

        func buttons(_ draft: SpoolDraft) -> some View {
            VStack(spacing: Space.medium) {
                PillButton(title: L("Save"), icon: .check, isBusy: state.isSaving) { store.send(.save) }
                    .disabled(!draft.isComplete || state.isSaving)
                if draft.id != nil {
                    PillButton(title: L("Move to the archive"), kind: .danger) { store.send(.requestArchive) }
                        .disabled(state.isSaving)
                        .confirmationDialog(
                            L("Move this spool to the archive?"),
                            isPresented: question(state.asksArchive) { store.send(.cancelArchive) },
                            titleVisibility: .visible,
                        ) {
                            Button(L("Move to the archive"), role: .destructive) { store.send(.confirmArchive) }
                            Button(L("Cancel"), role: .cancel) { store.send(.cancelArchive) }
                        } message: {
                            Text(L("You can restore the spool in Bambuddy."))
                        }
                }
                PillButton(title: L("Cancel"), kind: .normal) { store.send(.closeSpool) }
                    .disabled(state.isSaving)
                #if !os(Android)
                    .discardQuestion(store)
                #endif
            }
        }

        func change<Value>(_ path: WritableKeyPath<SpoolDraft, Value>, _ value: Value) {
            guard var draft = state.draft else { return }
            draft[keyPath: path] = value
            store.send(.edit(draft))
        }
    }

    extension View {
        /// Asks before the form of a spool loses the changes.
        func discardQuestion(_ store: FilamentStore) -> some View {
            confirmationDialog(
                L("Close the form without your changes?"),
                isPresented: question(store.state.asksDiscard) { store.send(.keepChanges) },
                titleVisibility: .visible,
            ) {
                Button(L("Discard the changes"), role: .destructive) { store.send(.discardChanges) }
                Button(L("Continue editing"), role: .cancel) { store.send(.keepChanges) }
            }
        }
    }
#endif
