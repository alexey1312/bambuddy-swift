#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The camera on the full screen. A person can enlarge the picture and move it.
    struct CameraScreen: View {
        static let zooms = [1.0, 2.0, 3.0]
        static let ratio = 16.0 / 9.0

        let camera: CameraModel
        let printer: PrinterSnapshot
        let onClose: () -> Void
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @State var zoom = 1.0

        var body: some View {
            ZStack(alignment: .bottom) {
                GeometryReader { area in
                    let width = min(area.size.width, area.size.height * Self.ratio)
                    ScrollView(zoom > 1 ? [.horizontal, .vertical] : []) {
                        CameraView(camera, printer: printer, isStream: true)
                            .frame(width: width * zoom, height: width * zoom / Self.ratio)
                            .frame(minWidth: area.size.width, minHeight: area.size.height)
                    }
                }
                buttons.padding(Space.regular)
            }
            .background(Color.black)
            #if !os(Android)
                .gesture(MagnifyGesture().onEnded { value in
                    select(min(max(zoom * value.magnification, 1), 3))
                })
            #endif
        }

        var buttons: some View {
            HStack(spacing: Space.medium) {
                button(.minus, L("Smaller"), isPossible: zoom > 1) {
                    select(Self.zooms.last { $0 < zoom } ?? 1)
                }
                Text(verbatim: "\(Int(zoom.rounded()))×").role(.label, ink: Color.white).steadyDigits()
                button(.plus, L("Larger"), isPossible: zoom < 3) {
                    select(Self.zooms.first { $0 > zoom } ?? 3)
                }
                Spacer()
                button(.close, L("Close"), isPossible: true, action: onClose)
            }
            .readable(480)
        }

        func select(_ value: Double) {
            withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.roll)) { zoom = value }
        }

        func button(
            _ icon: Icon, _ name: String, isPossible: Bool, action: @escaping () -> Void,
        ) -> some View {
            Button(action: action) {
                IconView(icon).role(.label, ink: Color.white)
                    .frame(width: Target.height, height: Target.height)
                    .background(Color(filament: "11161D").opacity(0.9))
                    .clipShape(Circle())
                    .opacity(isPossible ? 1 : 0.45)
            }
            .pressable()
            .disabled(!isPossible)
            .accessibilityLabel(Text(name))
        }
    }

    /// The camera at the start of a printer. A tap opens it on the full screen.
    struct CameraButton: View {
        let camera: CameraModel
        let store: PrinterDetailStore

        var body: some View {
            let isOffline = store.state.status.phase == .offline
            Button { store.send(.openPanel(.camera)) } label: {
                CameraView(camera, printer: store.state.snapshot, isStream: true)
                    .overlay(alignment: .bottomTrailing) {
                        if !isOffline {
                            IconView(.expand).role(.small, ink: Color.white)
                                .frame(width: 32, height: 32)
                                .background(Color(filament: "11161D").opacity(0.9))
                                .clipShape(Circle())
                                .padding(Space.medium)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.large))
            }
            .pressable()
            .disabled(isOffline)
            .accessibilityLabel(Text(L("Camera on the full screen")))
        }
    }

    /// Tells why the values of a printer are old.
    struct PrinterAgeNote: View {
        let status: PrinterStatus
        let main: MainStore

        var body: some View {
            if main.state.isStale {
                ConnectionNotes(store: main)
            } else if status.phase == .offline {
                Banner(text: L("The printer has no connection to the server. This is its last state."))
            }
        }
    }

    /// The problems of a printer. A known problem has its next step in the language of the app.
    struct ProblemList: View {
        let store: PrinterDetailStore

        var status: PrinterStatus {
            store.state.status
        }

        var body: some View {
            if !status.problems.isEmpty {
                VStack(alignment: .leading, spacing: Space.small) {
                    ForEach(status.problems) { problem in
                        if let step = status.step(for: problem) {
                            EmptySlotNote(step: step)
                        } else {
                            Banner(
                                text: problem.message,
                                tone: problem.severity == .error ? .danger : problem.needsUser ? .warning : .calm,
                            )
                        }
                        ProblemAnswers(problem: problem, store: store)
                    }
                    Button { store.send(.clearProblems) } label: {
                        Text(L("Hide these messages")).role(.label, .accent).frame(minHeight: Target.height)
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.state.canSend(.clearProblems))
                }
                .confirmationDialog(
                    store.state.question?.answer.question ?? "",
                    isPresented: question(store.state.question != nil) { store.send(.cancelAnswer) },
                    titleVisibility: .visible,
                ) {
                    if let answer = store.state.question?.answer {
                        Button(answer.title, role: .destructive) { store.send(.confirmAnswer) }
                    }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelAnswer) }
                } message: {
                    Text(store.state.question?.answer.warning ?? "")
                }
            }
        }
    }

    /// The answers that the printer accepts for a problem.
    struct ProblemAnswers: View {
        let problem: PrinterProblem
        let store: PrinterDetailStore

        var body: some View {
            if problem.needsDisplay {
                Text(L("Answer on the display of the printer.")).role(.detail, .muted)
            }
            ForEach(problem.answers, id: \.self) { answer in
                PillButton(title: answer.title, kind: answer.kind, isBusy: store.state.isSending(problem, answer)) {
                    store.send(.answer(problem.code, answer))
                }
                .disabled(!store.state.canAnswer(problem, answer))
            }
        }
    }

    struct EmptySlotNote: View {
        let step: String

        var body: some View {
            HStack(alignment: .top, spacing: Space.medium) {
                IconView(.filament).role(.heading, .warning)
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(L("The filament ended")).role(.label)
                    Text(step).role(.detail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Space.regular)
            .background(Color.app(.warningTint))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
            .spokenAsOne()
        }
    }
#endif
