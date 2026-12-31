#if os(iOS) || os(macOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    enum LayersScreen {
        // Skip has no way to the graphics processor, so the Android app does not show the layers yet.
        #if os(Android)
            static let isAvailable = false
        #else
            static let isAvailable = true
        #endif
    }

    extension View {
        /// The layers of a sliced file. Each section shows only the file that it opened.
        @ViewBuilder func showsLayers(_ store: LayersStore?, _ origin: PrintJob.Origin) -> some View {
            #if os(Android)
                self
            #else
                if let store {
                    let isShown = Binding(
                        get: { store.state.file?.origin == origin }, set: { if !$0 { store.send(.close) } },
                    )
                    #if os(iOS)
                        fullScreenCover(isPresented: isShown) { LayersView(store: store) }
                    #else
                        sheet(isPresented: isShown) {
                            LayersView(store: store)
                                .frame(minWidth: 860, idealWidth: 1080, minHeight: 560, idealHeight: 720)
                        }
                    #endif
                } else {
                    self
                }
            #endif
        }
    }
#endif

#if os(iOS) || os(macOS)
    /// The model from its lines of plastic. The controls never cover the drawing.
    struct LayersView: View {
        /// The controls go to the side of the drawing from this width.
        static let wide = 700.0

        let store: LayersStore
        /// It compiles its program, so the screen makes it one time.
        @State var renderer = LayerRenderer()
        @State var resets = 0
        @State var size = CGSize.zero
        @State var barHeight = 0.0
        @Environment(\.colorScheme) var scheme

        var state: LayersState {
            store.state
        }

        var isWide: Bool {
            size.width >= Self.wide
        }

        var body: some View {
            Group {
                if let plan = state.plan, let renderer {
                    ready(plan, renderer)
                } else {
                    VStack(spacing: 0) {
                        LayersBar(store: store, onReset: nil)
                        LayersWait(store: store, isPossible: renderer != nil)
                    }
                    .background(Color.app(.base))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            // Larger controls leave no space for the drawing.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }

        @ViewBuilder func ready(_ plan: LayerPlan, _ renderer: LayerRenderer) -> some View {
            if isWide {
                HStack(spacing: 0) {
                    drawing(plan, renderer)
                    VStack(alignment: .leading, spacing: Space.medium) {
                        ColoringPicker(store: store)
                        ScrollView { LegendList(store: store, plan: plan) }
                        LayerControls(store: store, plan: plan)
                    }
                    .padding(Space.regular)
                    .frame(width: 344)
                    .background(Color.app(.base).ignoresSafeArea())
                }
                .background(Color.app(.group).ignoresSafeArea())
            } else {
                VStack(spacing: 0) {
                    drawing(plan, renderer)
                    VStack(spacing: Space.small) {
                        LegendRows(store: store, plan: plan)
                        LayerControls(store: store, plan: plan)
                            .padding(.horizontal, Space.regular)
                    }
                    .padding(.top, Space.medium)
                    .padding(.bottom, Space.small)
                    .background(Color.app(.base).ignoresSafeArea())
                }
                .background(Color.app(.group).ignoresSafeArea())
            }
        }

        func drawing(_ plan: LayerPlan, _ renderer: LayerRenderer) -> some View {
            LayerCanvas(
                renderer: renderer,
                scene: LayerScene(
                    plan: plan, layer: state.layer - 1, look: state.look, coloring: state.coloring,
                    hiddenKinds: state.hiddenKinds, hiddenFilaments: state.hiddenFilaments, isDark: scheme == .dark,
                ),
                insets: .init(top: barHeight, right: LayerRail.width), resets: resets,
            )
            .ignoresSafeArea(edges: isWide ? .all : .top)
            .accessibilityElement()
            .accessibilityLabel(Text(state.look == .model ? L("Drawing of the model") : L("Drawing of one layer")))
            .accessibilityValue(Text(LayerControls.text(state)))
            .overlay(alignment: .trailing) {
                LayerRail(store: store, plan: plan)
                    .padding(.top, barHeight + Space.small)
                    .padding(.bottom, Space.small)
            }
            .overlay(alignment: .top) {
                VStack(spacing: Space.small) {
                    LayersBar(store: store) { resets += 1 }
                    HStack(spacing: Space.small) {
                        Picker(L("View"), selection: Binding(
                            get: { state.look }, set: { store.send(.setLook($0)) },
                        )) {
                            Text(L("Model")).tag(LayersState.Look.model)
                            Text(L("Layer")).tag(LayersState.Look.layer)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 240, alignment: .leading)
                        Spacer(minLength: 0)
                        if !isWide {
                            ColoringMenu(store: store)
                        }
                    }
                    .padding(.horizontal, Space.regular)
                }
                .onGeometryChange(for: Double.self) { Double($0.size.height) } action: { barHeight = $0 }
            }
        }
    }

    /// The way back, the name with the plate, and the button that shows the complete model.
    struct LayersBar: View {
        let store: LayersStore
        let onReset: (() -> Void)?

        var state: LayersState {
            store.state
        }

        var body: some View {
            HStack(spacing: Space.small) {
                RoundButton(.close, L("Close")) { store.send(.close) }
                    .keyboardShortcut(.cancelAction)
                VStack(spacing: 0) {
                    Text(state.file?.name ?? "").role(.label).lineLimit(1).truncationMode(.middle)
                        .accessibilityAddTraits(.isHeader)
                    if state.plates.count > 1 {
                        plates
                    }
                }
                .frame(maxWidth: .infinity)
                if let onReset {
                    RoundButton(.expand, L("Show the complete model"), action: onReset)
                } else {
                    Color.clear.frame(width: Target.height, height: 1)
                }
            }
            .padding(Space.small)
        }

        var plates: some View {
            Menu {
                Picker(L("Plate"), selection: Binding(
                    get: { state.plate ?? 0 }, set: { store.send(.selectPlate($0)) },
                )) {
                    ForEach(state.plates) { plate in
                        Text(Words.list(String(plate.id), plate.name)).tag(plate.id)
                    }
                }
                .pickerStyle(.inline)
            } label: {
                HStack(spacing: Space.tiny) {
                    Text(L("Plate %1", Words.list(String(state.plate ?? 1), selectedPlate))).lineLimit(1)
                    IconView(.down)
                }
                .role(.small, .accent)
                .padding(.vertical, Space.tiny)
                .wholeArea()
            }
            .buttonStyle(.plain)
        }

        var selectedPlate: String? {
            state.plates.first { $0.id == state.plate }?.name
        }
    }

    /// The download, the reading and an error.
    struct LayersWait: View {
        let store: LayersStore
        /// false on a device without a graphics processor for this drawing.
        let isPossible: Bool

        var state: LayersState {
            store.state
        }

        var body: some View {
            VStack(spacing: Space.medium) {
                Spacer(minLength: 0)
                if !isPossible {
                    note(L("This device cannot draw the layers."), nil)
                } else if state.phase == .failed {
                    IconView(.warning).role(.screen, .muted)
                    note(L("The layers did not load"), state.error?.message)
                } else {
                    LayerPile(part: state.phase == .loading ? state.progress ?? 0 : 1)
                    if state.phase == .loading {
                        note(L("Loading the layers"), nil)
                        ProgressView(value: state.progress ?? 0).tint(Color.app(.accent)).frame(maxWidth: 320)
                            .accessibilityHidden(true)
                        Text(amount).role(.detail).steadyDigits()
                        Text(L("A large file can take a minute.")).role(.small, .muted)
                    } else {
                        note(L("Reading the layers"), nil)
                        ProgressView()
                    }
                }
                Spacer(minLength: 0)
                Group {
                    if state.phase == .failed, isPossible {
                        PillButton(title: L("Try again")) { store.send(.retry) }
                    } else {
                        PillButton(title: L("Cancel"), kind: .normal) { store.send(.close) }
                    }
                }
                .readable(520)
            }
            .padding(Space.regular)
            .frame(maxWidth: .infinity)
        }

        var amount: String {
            guard let total = state.total else {
                return state.received > 0 ? Words.size(state.received) : L("The server prepares the file…")
            }
            return L("%1 of %2", Words.size(state.received), Words.size(total))
        }

        @ViewBuilder func note(_ title: String, _ text: String?) -> some View {
            Text(title).role(.value).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            if let text {
                Text(text).role(.detail, .muted).multilineTextAlignment(.center)
            }
        }
    }

    /// A pile of layers that gets its color from below.
    struct LayerPile: View {
        static let widths = [144.0, 111, 99, 105, 108, 108, 105, 99, 90, 78]
        let part: Double
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        var body: some View {
            let full = Int((part * Double(Self.widths.count)).rounded(.down))
            VStack(spacing: Space.tiny) {
                ForEach(Self.widths.indices.reversed(), id: \.self) { index in
                    Capsule().fill(Color.app(index < full ? .accent : .well))
                        .frame(width: Self.widths[index], height: Space.small)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: Motion.layer), value: full)
            .accessibilityHidden(true)
        }
    }
#endif
