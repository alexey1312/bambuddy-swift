#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The layouts with two parts. In each one, the camera and the controls are visible without scrolling.
    extension PrinterDetailView {
        @ViewBuilder func parts(_ panes: WindowShape.Panes) -> some View {
            switch panes {
            case let .sides(first, gap): sides(first, gap)
            case let .stacked(first, gap): stacked(first, gap)
            case .low, .column: low
            }
        }

        func sides(_ first: Double, _ gap: Double) -> some View {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Space.large) {
                            notes
                            camera
                            title
                            states
                            if status.phase.hasPrint || status.phase == .finished {
                                progress
                            }
                        }
                        .padding(Space.regular)
                        .background(alignment: .top) { glow }
                    }
                    fixedControls
                }
                .frame(width: first)
                Color.app(.group).frame(width: gap)
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.large) { values }.padding(Space.regular)
                }
                .frame(maxWidth: .infinity)
            }
        }

        /// The upper half stands and shows the camera. The hand is at the lower half.
        func stacked(_ first: Double, _ gap: Double) -> some View {
            VStack(spacing: 0) {
                camera
                    .padding(Space.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { glow }
                    .frame(height: first)
                    .clippedOnAndroid()
                Color.app(.group).frame(height: gap)
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.large) {
                        if status.phase.hasPrint, floatsControls {
                            controls
                        }
                        title
                        notes
                        states
                        if status.phase.hasPrint, !floatsControls {
                            controls
                        }
                        if status.phase.hasPrint || status.phase == .finished {
                            progress
                        }
                        values
                    }
                    .column()
                }
            }
        }

        var low: some View {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    camera
                    Spacer(minLength: 0)
                }
                .padding(.leading, Space.regular)
                .frame(maxWidth: .infinity)
                .background { glow }
                .clippedOnAndroid()
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: Space.regular) {
                            notes
                            title
                            if status.phase.hasPrint || status.phase == .finished {
                                shortProgress
                            }
                            states
                            values
                        }
                        .padding(Space.regular)
                    }
                    fixedControls
                }
                .frame(maxWidth: .infinity)
            }
        }

        @ViewBuilder var fixedControls: some View {
            if status.phase.hasPrint {
                controls.padding(.horizontal, Space.regular).padding(.vertical, Space.small)
            }
        }

        /// The progress without the picture, for a small part of the screen.
        var shortProgress: some View {
            HStack(alignment: .firstTextBaseline, spacing: Space.small) {
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(status.progressText ?? "").role(.screen, ink: .ink(filament: status.activeColor, in: scheme))
                        .fixedSize().rollingDigits(status.progressText)
                    Text(status.layerText ?? "").role(.detail, .muted).rollingDigits(status.layerText)
                }
                Spacer(minLength: Space.small)
                if status.phase == .printing, let minutes = status.remainingMinutes {
                    VStack(alignment: .trailing, spacing: Space.hair) {
                        Text(Words.duration(minutes: minutes)).role(.label).rollingDigits(minutes)
                        Text(status.endText() ?? "").role(.detail, .muted)
                    }
                }
            }
            .spokenAsOne()
        }
    }

    /// The two large controls of a print.
    extension PrinterDetailView {
        var floatsControls: Bool {
            #if os(Android)
                false
            #else
                Self.floatsControls(status, isLargeText: isLargeText)
            #endif
        }

        /// Large text needs the full screen, so the controls are then a part of the page.
        /// A problem with its own buttons comes first: nothing must cover it.
        static func floatsControls(_ status: PrinterStatus, isLargeText: Bool) -> Bool {
            !isLargeText && status.problems.allSatisfy(\.answers.isEmpty)
        }

        @ViewBuilder var controls: some View {
            if isLargeText {
                buttons
            } else {
                // “Continue” in Russian and Kazakh is long for one side of a fold.
                buttons.minimumScaleFactor(0.7)
            }
        }

        /// A second line would divide the word.
        var lines: Int {
            isLargeText ? 2 : 1
        }

        var buttons: some View {
            AdaptiveRow(spacing: Space.medium) {
                if status.phase == .paused {
                    PillButton(title: L("Resume"), icon: .play, isBusy: state.command == .resume, lines: lines) {
                        store.send(.resume)
                    }
                    .disabled(!state.canSend(.resume))
                } else {
                    PillButton(title: L("Pause"), icon: .pause, isBusy: state.command == .pause, lines: lines) {
                        store.send(.pause)
                    }
                    .disabled(!state.canSend(.pause))
                }
                PillButton(
                    title: L("Stop"), icon: .stop, kind: .danger, isBusy: state.command == .stop, lines: lines,
                ) {
                    store.send(.requestStop)
                }
                .disabled(!state.canSend(.stop))
            }
        }
    }

    /// The question and the panels of a printer.
    struct PrinterDialogs: ViewModifier {
        let main: MainModel
        let store: PrinterDetailStore
        let detail: PrinterDetailModel

        init(main: MainModel, detail: PrinterDetailModel) {
            self.main = main
            store = Store.of(detail)
            self.detail = detail
        }

        var state: PrinterDetailState {
            store.state
        }

        func body(content: Content) -> some View {
            content
                .confirmationDialog(
                    L("Stop this print?"), isPresented: question(state.confirmsStop) { store.send(.cancelStop) },
                    titleVisibility: .visible,
                ) {
                    Button(L("Stop the print"), role: .destructive) { store.send(.confirmStop) }
                    Button(L("Continue printing"), role: .cancel) { store.send(.cancelStop) }
                } message: {
                    Text(L("You cannot continue a print after a stop."))
                }
                .sheet(isPresented: Binding(
                    get: { state.panel != nil && state.panel != .camera }, set: { if !$0 { store.send(.closePanel) } },
                )) {
                    PrinterPanelView(main: main, detail: detail)
                }
            #if os(macOS)
                .sheet(isPresented: showsCamera) { fullCamera.frame(width: 960, height: 600) }
            #else
                .fullScreenCover(isPresented: showsCamera) { fullCamera }
            #endif
        }

        var showsCamera: Binding<Bool> {
            Binding(get: { state.panel == .camera }, set: { if !$0 { store.send(.closePanel) } })
        }

        var fullCamera: some View {
            CameraScreen(camera: main.camera(for: state.snapshot.id), printer: state.snapshot) {
                store.send(.closePanel)
            }
        }
    }

    extension View {
        /// On Android the light of the filament covers the title. On Apple systems it fades out behind the bars.
        func clippedOnAndroid() -> some View {
            #if os(Android)
                clipped()
            #else
                self
            #endif
        }
    }
#endif
