#if os(tvOS)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    /// One printer: the camera with its controls, and the facts of the print next to it.
    struct TVPrinterView: View {
        let main: MainModel
        let store: PrinterDetailStore
        @FocusState private var isCameraFocused: Bool

        var state: PrinterDetailState {
            store.state
        }

        var status: PrinterStatus {
            state.status
        }

        var body: some View {
            HStack(alignment: .top, spacing: TVSize.column) {
                VStack(spacing: TVSize.gap) {
                    camera
                    controls
                }
                .frame(width: TVSize.camera)
                facts
            }
            .frame(maxWidth: TVSize.page)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { glow }
            .tvPage()
            // A second press after the opening must not pause a print, so the focus starts on the camera.
            .defaultFocus($isCameraFocused, true)
            .fullScreenCover(isPresented: Binding(
                get: { state.panel == .camera }, set: { if !$0 { store.send(.closePanel) } },
            )) {
                largeCamera
            }
            .confirmationDialog(
                L("Stop this print?"), isPresented: Binding(
                    get: { state.confirmsStop }, set: { if !$0 { store.send(.cancelStop) } },
                ), titleVisibility: .visible,
            ) {
                Button(L("Stop the print"), role: .destructive) { store.send(.confirmStop) }
                Button(L("Continue printing"), role: .cancel) { store.send(.cancelStop) }
            } message: {
                Text(L("You cannot continue a print after a stop."))
            }
        }

        var camera: some View {
            Button { store.send(.openPanel(.camera)) } label: {
                CameraView(main.camera(for: state.snapshot.id), printer: state.snapshot, isStream: true)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.card))
            }
            .buttonStyle(FocusButtonStyle(radius: Radius.card))
            .focused($isCameraFocused)
            .accessibilityLabel(Text(L("Camera on the full screen")))
        }

        /// A button measures its label in the safe area, also when the button itself ignores it.
        /// So the label gets the size of the screen directly.
        var largeCamera: some View {
            GeometryReader { screen in
                Button { store.send(.closePanel) } label: {
                    CameraView(main.camera(for: state.snapshot.id), printer: state.snapshot, isStream: true)
                        .overlay(alignment: .bottom) {
                            // Some televisions cut the edge of the picture off.
                            TVRibbon(
                                printer: state.snapshot,
                                isLarge: true,
                                margin: (screen.size.width - TVSize.page) / 2,
                            )
                        }
                        .frame(width: screen.size.width, height: screen.size.height)
                }
                .buttonStyle(QuietStyle())
            }
            .ignoresSafeArea()
            .tvPage()
        }

        @ViewBuilder var glow: some View {
            if status.phase.hasPrint {
                FilamentGlow(color: Color(filament: status.activeColor), isActive: status.phase == .printing)
                    .scaleEffect(3.4)
            }
        }

        var controls: some View {
            // "Down" from the camera goes to the center. So "Stop" is at the end, and "Pause" is in the center.
            HStack(spacing: Space.section) {
                if let isLightOn = status.isLightOn, status.phase != .offline {
                    TVButton(title: isLightOn ? L("Light off") : L("Light on"), icon: .light) {
                        store.send(.setLight(!isLightOn))
                    }
                }
                if state.canSend(.resume) {
                    TVButton(title: L("Resume"), icon: .play) { store.send(.resume) }
                } else if state.canSend(.pause) {
                    TVButton(title: L("Pause"), icon: .pause) { store.send(.pause) }
                }
                if state.canSend(.stop) {
                    TVButton(title: L("Stop"), icon: .stop, kind: .danger) { store.send(.requestStop) }
                }
            }
            .frame(minHeight: TVSize.control)
            .focusSection()
        }

        var facts: some View {
            VStack(alignment: .leading, spacing: Space.section) {
                VStack(alignment: .leading, spacing: Space.small) {
                    Text(state.snapshot.printer.name).tv(.screen).lineLimit(1).minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    if status.phase.hasPrint, let job = status.jobName {
                        Text(job).tv(.body, .muted).lineLimit(2)
                    }
                    TVStatus(status: status)
                }
                if let note {
                    TVNote(text: note.text, tone: note.tone)
                }
                if status.phase.hasPrint {
                    VStack(alignment: .leading, spacing: Space.medium) {
                        Text(status.progressText ?? "").tv(.screen, ink: .ink(filament: status.activeColor, in: .dark))
                            .rollingDigits(status.progressText)
                        TVProgress(status: status).frame(height: TVSize.bar).clipShape(Capsule())
                        if let end = status.endText() {
                            Text(end).tv(.body, .muted).monospacedDigit()
                        }
                    }
                }
                VStack(spacing: Space.regular) { values }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        @ViewBuilder var values: some View {
            if status.phase == .printing, let minutes = status.remainingMinutes {
                TVFact(name: L("Time left"), value: Words.duration(minutes: minutes))
            }
            if status.phase.hasPrint, let layer = status.layer {
                TVFact(name: L("Layers"), value: status.totalLayers.map { "\(layer) / \($0)" } ?? "\(layer)")
            }
            if status.phase != .offline {
                temperature(status.secondNozzle == nil ? L("Nozzle") : L("Left nozzle"), status.nozzle)
                temperature(L("Right nozzle"), status.secondNozzle)
                temperature(L("Bed"), status.bed)
                temperature(L("Chamber"), status.chamber)
                if let filament = status.activeFilament, let name = filament.name ?? filament.material {
                    TVFact(name: L("Filament"), value: name, color: filament.color)
                }
            }
        }

        @ViewBuilder func temperature(_ name: String, _ value: Temperature?) -> some View {
            if let value {
                TVFact(name: name, value: Words.temperature(value) + Words.target(value))
            }
        }

        /// The most important message. An error of the last command comes first.
        var note: (text: String, tone: PrinterStatus.Tone)? {
            let watch = Store.of(main.watch).state
            if let error = state.error {
                return (error.message, .danger)
            }
            if watch.hasAlarm(state.snapshot.id), let alarm = watch.verdict(state.snapshot.id) {
                return (alarm.word, alarm.tone)
            }
            if let problem = status.mainProblem {
                return (status.line(for: problem), status.tone)
            }
            if status.phase == .offline {
                return (L("The printer has no connection to the server. This is its last state."), .warning)
            }
            return nil
        }
    }

    /// The camera on the full screen is the only control, so it needs no sign of the focus.
    private struct QuietStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
        }
    }
#endif
