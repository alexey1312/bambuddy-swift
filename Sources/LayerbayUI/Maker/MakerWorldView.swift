#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The site in the app. The button above it belongs to the app, not to the page.
    struct MakerWorldView: View {
        let main: MainModel
        let store: BrowseStore
        let importStore: ImportStore
        let mainStore: MainStore
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        init(main: MainModel) {
            self.main = main
            store = Store.of(main.browse)
            importStore = Store.of(main.importer)
            mainStore = Store.of(main)
        }

        var state: BrowseState {
            store.state
        }

        var body: some View {
            NavigationStack(path: .constant([Int]())) {
                VStack(spacing: 0) {
                    notes
                    if state.isDemo {
                        example
                    } else {
                        site
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .navigation) {
                        if state.canGoBack {
                            Button { store.send(.goBack) } label: { Icon.back.image }
                                .accessibilityLabel(Text(L("Back")))
                        }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button { store.send(.enterLink) } label: { Icon.link.image }
                            .accessibilityLabel(Text(L("Paste a link")))
                    }
                    if !state.isDemo {
                        ToolbarItem(placement: .primaryAction) {
                            Menu {
                                Button(L("Start page of MakerWorld")) { store.send(.goHome) }
                                Button(L("Load the page again")) { store.send(.reload) }
                                Button(L("Open in the browser")) { store.send(.openInBrowser) }
                            } label: {
                                Icon.more.image
                            }
                            .accessibilityLabel(Text(L("Page")))
                        }
                    }
                }
                .section(.makerWorld, mainStore)
                #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                #endif
            }
            .sheet(isPresented: Binding(
                get: { importStore.state.isOpen }, set: { if !$0 { importStore.send(.close) } },
            )) {
                ImportView(store: importStore, images: main.images)
            }
        }

        var notes: some View {
            VStack(spacing: Space.small) {
                if mainStore.state.isStale {
                    Banner(text: L("The server does not answer. This data is old."))
                }
                if state.hasCancelledDownload {
                    Banner(
                        text: L("Your server downloads the files, not this device. Use “Save to Bambuddy”."),
                        onClose: { store.send(.dismissNote) },
                    )
                }
            }
            .padding(.horizontal, Space.regular)
        }

        var site: some View {
            ZStack(alignment: .bottom) {
                if state.hasOpened {
                    SiteView(store: store).accessibilityLabel(Text(L("MakerWorld")))
                }
                if state.hasFailed {
                    EmptyNote(
                        icon: .globe, title: L("MakerWorld does not open"),
                        text: L("Check the internet connection of this device."), button: L("Try again"),
                    ) { store.send(.reload) }
                        .frame(maxHeight: .infinity)
                        .background(Color.app(.base))
                }
                saveButton
            }
            .overlay(alignment: .top) {
                if state.isLoading {
                    LayerLine()
                }
            }
        }

        /// The button comes up from the plate when the page has a model.
        var saveButton: some View {
            Group {
                if state.link != nil, !state.hasFailed {
                    PillButton(title: L("Save to Bambuddy"), icon: .save) { store.send(.save) }
                        .frame(maxWidth: 320)
                        .shadow(color: Color.black.opacity(0.25), radius: 14, y: 6)
                        .padding(.horizontal, Space.regular)
                        .padding(.bottom, Space.large)
                        .transition(
                            reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity),
                        )
                }
            }
            .animation(
                reduceMotion ? nil : .spring(duration: Motion.change * 2, bounce: 0.3), value: state.link != nil,
            )
        }

        var exampleText: String {
            L("Find a model and save it to your server. The demo has one example and does not load the site.")
        }

        /// The demo does not load the site: a person can see it without a network.
        var example: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    PrintingVase(height: 260).frame(maxWidth: .infinity)
                    Text(L("The site opens here")).role(.heading).accessibilityAddTraits(.isHeader)
                    Text(exampleText)
                        .role(.body, .muted)
                    PillButton(title: L("Save to Bambuddy"), icon: .save) { store.send(.save) }
                }
                .column()
            }
        }
    }

    /// A new layer goes over the page while it loads.
    struct LayerLine: View {
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @State var isRight = false

        var body: some View {
            GeometryReader { area in
                Capsule().fill(Color.app(.accent))
                    .frame(width: area.size.width * 0.35, height: 3)
                    .offset(x: reduceMotion ? 0 : isRight ? area.size.width : -area.size.width * 0.35)
                    .animation(.easeInOut(duration: Motion.sweep).repeatForever(autoreverses: false), value: isRight)
            }
            .frame(height: 3)
            .onAppear { isRight = true }
            .accessibilityHidden(true)
        }
    }
#endif
