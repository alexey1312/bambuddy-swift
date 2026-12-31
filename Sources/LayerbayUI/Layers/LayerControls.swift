#if os(iOS) || os(macOS)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The number of the layer, the slider and the two checks before a print.
    struct LayerControls: View {
        let store: LayersStore
        let plan: LayerPlan
        @Environment(\.colorScheme) var scheme

        var state: LayersState {
            store.state
        }

        static func text(_ state: LayersState) -> String {
            let layer = L("Layer %1 of %2", String(state.layer), String(state.count))
            return Words.list(layer, state.height.map { L("%1 mm", Words.number(($0 * 100).rounded() / 100)) })
        }

        var body: some View {
            VStack(spacing: Space.small) {
                Text(Self.text(state)).role(.label).steadyDigits().frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                HStack(spacing: Space.small) {
                    step(.minus, L("One layer down"), -1, isPossible: state.layer > 1)
                        .keyboardShortcut(.downArrow, modifiers: [])
                    slider
                    step(.plus, L("One layer up"), 1, isPossible: state.layer < state.count)
                        .keyboardShortcut(.upArrow, modifiers: [])
                }
                HStack(spacing: Space.small) {
                    check(L("First layer"), nil, isOn: state.layer == 1 && state.look == .layer) {
                        store.send(.showFirstLayer)
                    }
                    if let last = plan.lastSupport {
                        check(L("Supports"), .support, isOn: state.layer == last + 1 && state.look == .model) {
                            store.send(.showSupports)
                        }
                    } else {
                        Text(L("No supports")).role(.label, .muted)
                            .frame(maxWidth: .infinity, minHeight: Target.height)
                    }
                }
            }
        }

        @ViewBuilder var slider: some View {
            if state.count > 1 {
                VStack(spacing: 0) {
                    Slider(
                        value: Binding(
                            get: { Double(state.layer) }, set: { store.send(.setLayer(Int($0.rounded()))) },
                        ),
                        in: 1 ... Double(state.count),
                    )
                    .tint(Color.app(.accent))
                    .accessibilityLabel(Text(L("Layer")))
                    .accessibilityValue(Text(Self.text(state)))
                    .accessibilityAdjustableAction { direction in
                        store.send(.step(direction == .increment ? 1 : -1))
                    }
                    supports
                }
            } else {
                Spacer()
            }
        }

        /// The layers with supports, below the same place of the slider.
        var supports: some View {
            Canvas { context, size in
                let color = Color(LineKind.support.color(in: scheme))
                // The middle of the button goes not to the end of the slider.
                let edge = 10.0
                let one = (size.width - edge * 2) / Double(max(state.count - 1, 1))
                for range in plan.supports {
                    let start = edge + Double(range.lowerBound) * one
                    let width = max(Double(range.count - 1) * one, 2)
                    let line = Path(roundedRect: CGRect(x: start, y: 0, width: width, height: 4), cornerRadius: 2)
                    context.fill(line, with: .color(color))
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }

        func step(_ icon: Icon, _ name: String, _ count: Int, isPossible: Bool) -> some View {
            RoundButton(icon, name) { store.send(.step(count)) }
                .buttonRepeatBehavior(.enabled)
                .disabled(!isPossible)
                .opacity(isPossible ? 1 : 0.4)
        }

        func check(_ name: String, _ kind: LineKind?, isOn: Bool, action: @escaping () -> Void) -> some View {
            Button(action: action) {
                HStack(spacing: Space.small) {
                    if let kind {
                        LineSwatch(color: Color(kind.color(in: scheme)), isHidden: false)
                    }
                    Text(name).lineLimit(1).minimumScaleFactor(0.7)
                }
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
