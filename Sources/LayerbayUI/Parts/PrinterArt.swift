#if os(iOS) || os(macOS) || os(Android)
    import LayerbayDesign
    import SwiftUI

    /// The printer of the "Add a printer" screens, with a sign of what occurs now.
    struct PrinterArt: View {
        enum Sign: Equatable {
            case none
            /// The server looks for printers or talks to one.
            case network(isActive: Bool)
            case done
        }

        let sign: Sign
        var isEmpty = false
        /// The picture of the drawing in `docs/design/printer.svg`.
        static let size = CGSize(width: 208, height: 160)

        var body: some View {
            Image(isEmpty ? "SetupPrinterEmpty" : "SetupPrinter", bundle: .module)
                .resizable().scaledToFit().frame(width: Self.size.width, height: Self.size.height)
                .overlay(alignment: .bottomTrailing) {
                    if sign == .done {
                        DoneSign()
                    }
                }
                // The sign has its own place, so it never covers the printer.
                .frame(width: Self.size.width + 2 * NetworkSign.size)
                .overlay(alignment: .topTrailing) {
                    if case let .network(isActive) = sign {
                        NetworkSign(isActive: isActive)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityHidden(true)
        }
    }

    /// Waves go out from the sign while the server works. At rest nothing moves.
    struct NetworkSign: View {
        static let size = 64.0

        let isActive: Bool
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        var body: some View {
            ZStack {
                if isActive, !reduceMotion {
                    SignWave()
                }
                Circle().fill(Color.app(.tint)).frame(width: Self.size, height: Self.size)
                IconView(.wifi).role(.screen, .accent).steadyIcon()
            }
            .frame(width: Self.size, height: Self.size)
            .padding(Space.small)
        }
    }

    struct SignWave: View {
        @State var isFar = false

        var body: some View {
            Circle().fill(Color.app(.tint))
                .frame(width: NetworkSign.size, height: NetworkSign.size)
                .scaleEffect(isFar ? 1.5 : 1)
                .opacity(isFar ? 0 : 0.9)
                .onAppear {
                    withAnimation(.easeOut(duration: Motion.sweep).repeatForever(autoreverses: false)) { isFar = true }
                }
        }
    }

    struct DoneSign: View {
        @Environment(\.accessibilityReduceMotion) var reduceMotion
        @State var isVisible = false

        var body: some View {
            IconView(.check).role(.screen, .onPrimary).steadyIcon()
                .frame(width: NetworkSign.size, height: NetworkSign.size)
                .background(Color.app(.accent))
                .clipShape(Circle())
                .overlay { Circle().stroke(Color.app(.base), lineWidth: 4) }
                .scaleEffect(isVisible || reduceMotion ? 1 : 0.3)
                .onAppear {
                    withAnimation(.spring(duration: Motion.roll, bounce: 0.4)) { isVisible = true }
                }
        }
    }

    /// Where the code is: a display with network data and one marked line. No real printer looks like this.
    struct CodeDisplay: View {
        var body: some View {
            VStack(alignment: .leading, spacing: Space.tiny) {
                Capsule().fill(Color.white.opacity(0.35)).frame(width: 34, height: 4)
                Capsule().fill(Color.white.opacity(0.35)).frame(width: 52, height: 4)
                HStack(spacing: Space.tiny) {
                    ForEach(0 ..< 8, id: \.self) { _ in
                        Circle().fill(Color(filament: "71E2C7")).frame(width: 5, height: 5)
                    }
                }
                .padding(Space.tiny)
                .overlay { RoundedRectangle(cornerRadius: 5).stroke(Color(filament: "71E2C7"), lineWidth: 1.5) }
            }
            .padding(Space.small)
            .frame(width: 96, height: 60)
            .background(Color(filament: "192126"))
            .clipShape(RoundedRectangle(cornerRadius: Radius.small))
            .accessibilityHidden(true)
        }
    }
#endif
