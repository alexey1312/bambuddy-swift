#if os(iOS)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI
    import UIKit

    /// The camera with a frame for the code. The controls are at the bottom: the other hand holds the spool.
    struct ScanCamera: View {
        let store: ScanStore

        var state: ScanState {
            store.state
        }

        /// The camera does not work, but the reader can.
        var isBlind: Bool {
            state.problem == .noCamera || state.problem == .noPermission
        }

        var body: some View {
            VStack(spacing: 0) {
                SheetBar(title: L("Scan a spool"), detail: nil, icon: .close, name: L("Close")) { store.send(.close) }
                ZStack {
                    if isBlind {
                        EmptyNote(icon: .camera, title: state.problem?.message ?? "", text: "")
                    } else {
                        CodeCamera(onCode: { store.send(.readCode($0)) }, onProblem: { store.send(.report($0)) })
                            .accessibilityLabel(Text(L("Camera")))
                        CodeFrame()
                    }
                    if state.isBusy {
                        ProgressView().controlSize(.large).tint(.white)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.app(.well))
                .clipped()
                controls
            }
        }

        var controls: some View {
            VStack(spacing: Space.small) {
                if state.problem == .otherCode {
                    Banner(text: ScanProblem.otherCode.message)
                } else if !isBlind {
                    Text(L("Point the camera at the code of the label.")).role(.body).multilineTextAlignment(.center)
                }
                if state.problem == .noPermission {
                    PillButton(title: L("Open the settings"), icon: .gear) {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                if TagReader.isAvailable {
                    PillButton(title: L("Read an NFC tag"), icon: .tag, kind: .normal) {
                        TagReader.shared.start { store.send(.readTag($0)) }
                    }
                }
                QuietButton(L("Show the list of spools")) { store.send(.close) }
            }
            .padding(Space.regular)
            .readable(560)
        }
    }

    /// Four corners around the place for the code.
    struct CodeFrame: View {
        var body: some View {
            Canvas { context, size in
                let half = min(size.width * 0.32, size.height * 0.4, 150)
                let arm = half * 0.35
                for (x, y) in [(-1.0, -1.0), (1, -1), (-1, 1), (1, 1)] {
                    let corner = CGPoint(x: size.width / 2 + x * half, y: size.height / 2 + y * half)
                    var path = Path()
                    path.move(to: CGPoint(x: corner.x, y: corner.y - y * arm))
                    path.addLine(to: corner)
                    path.addLine(to: CGPoint(x: corner.x - x * arm, y: corner.y))
                    context.stroke(
                        path, with: .color(.white), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round),
                    )
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
#endif
