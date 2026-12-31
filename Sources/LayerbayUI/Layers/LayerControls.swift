#if os(iOS) || os(macOS)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The number of the layer, the step of one layer and the checks before a print.
    struct LayerControls: View {
        let store: LayersStore
        let plan: LayerPlan

        var state: LayersState {
            store.state
        }

        static func text(_ state: LayersState) -> String {
            let layer = L("Layer %1 of %2", String(state.layer), String(state.count))
            return Words.list(layer, state.height.map { L("%1 mm", Words.number(($0 * 100).rounded() / 100)) })
        }

        var body: some View {
            VStack(spacing: Space.small) {
                HStack(spacing: Space.small) {
                    step(.minus, L("One layer down"), -1, isPossible: state.layer > 1)
                        .keyboardShortcut(.downArrow, modifiers: [])
                    Text(Self.text(state)).role(.label).steadyDigits().multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                    step(.plus, L("One layer up"), 1, isPossible: state.layer < state.count)
                        .keyboardShortcut(.upArrow, modifiers: [])
                }
                HStack(spacing: Space.small) {
                    check(L("First layer"), isOn: state.layer == 1 && state.look == .layer) {
                        store.send(.showFirstLayer)
                    }
                    if let last = plan.lastSupport {
                        check(L("Supports"), isOn: state.layer == last + 1 && state.look == .model) {
                            store.send(.showSupports)
                        }
                    } else {
                        Text(L("No supports")).role(.label, .muted).lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: Target.height)
                    }
                    check(L("All layers"), isOn: state.layer == state.count && state.look == .model) {
                        store.send(.setLook(.model))
                        store.send(.setLayer(state.count))
                    }
                }
            }
        }

        func step(_ icon: Icon, _ name: String, _ count: Int, isPossible: Bool) -> some View {
            RoundButton(icon, name) { store.send(.step(count)) }
                .buttonRepeatBehavior(.enabled)
                .disabled(!isPossible)
                .opacity(isPossible ? 1 : 0.4)
        }

        func check(_ name: String, isOn: Bool, action: @escaping () -> Void) -> some View {
            Button(action: action) {
                Text(name).lineLimit(1).minimumScaleFactor(0.6)
                    .role(.label, isOn ? .accent : .text)
                    .padding(.horizontal, Space.small)
                    .frame(maxWidth: .infinity, minHeight: Target.height)
                    .background(Color.app(isOn ? .tint : .group))
                    .clipShape(Capsule())
            }
            .pressable()
            .accessibilityAddTraits(isOn ? .isSelected : [])
        }
    }

    struct ColoringPicker: View {
        let store: LayersStore

        var body: some View {
            Picker(L("Colors"), selection: Binding(
                get: { store.state.coloring }, set: { store.send(.setColoring($0)) },
            )) {
                ForEach(LayersState.Coloring.allCases, id: \.self) { Text($0.word).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    struct ColoringMenu: View {
        let store: LayersStore

        var body: some View {
            Menu {
                ColoringPicker(store: store).pickerStyle(.inline)
            } label: {
                MenuFace(text: store.state.coloring.word)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L("Colors")))
            .accessibilityValue(Text(store.state.coloring.word))
        }
    }

    struct MenuFace: View {
        let text: String

        var body: some View {
            HStack(spacing: Space.tiny) {
                Text(text)
                IconView(.down)
            }
            .role(.detail, .accent)
            .padding(.horizontal, Space.medium)
            .frame(minHeight: 36)
            .background(Color.app(.base))
            .clipShape(Capsule())
            .frame(minHeight: Target.height)
            .wholeArea()
        }
    }
#endif
