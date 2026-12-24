#if os(iOS) || os(macOS)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI

    /// The printed object as a stack of layers. The layers below the progress have the color of the filament.
    struct LayerStack: View {
        let progress: Int
        let color: String?
        let size: Double

        static let count = 9
        @Environment(\.colorScheme) var scheme

        var body: some View {
            VStack(spacing: size * 0.03) {
                ForEach(0 ..< Self.count, id: \.self) { index in
                    // The first row is the top layer.
                    let isPrinted = Double(Self.count - index) / Double(Self.count) * 100 <= Double(max(progress, 4)) +
                        6
                    Capsule().fill(isPrinted ? Color.mark(filament: color, in: scheme) : Color.secondary.opacity(0.3))
                        .frame(width: width(index), height: size * 0.075)
                }
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        }

        /// A vase: narrow at the neck, wide in the middle.
        func width(_ index: Int) -> Double {
            let shape = [0.62, 0.5, 0.56, 0.72, 0.86, 0.94, 0.9, 0.78, 0.62]
            return size * shape[index]
        }
    }

    public extension LivePrint {
        var word: String {
            switch phase {
            case .paused: L("Paused")
            case .preparing: L("Preparing")
            case .finished: L("Finished")
            case .failed: L("Failed")
            default: L("Printing")
            }
        }

        /// The time or the state: the one thing that a person looks for.
        var headline: String {
            guard phase == .printing else { return word }
            return end.map { L("Ends at %1", Words.time($0)) } ?? word
        }

        var layerText: String? {
            guard isActive, let layer, let totalLayers else { return nil }
            return L("Layer %1 of %2", String(layer), String(totalLayers))
        }
    }

    struct ProgressBar: View {
        let progress: Int
        let color: String?
        @Environment(\.colorScheme) var scheme

        var body: some View {
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.25))
                    Capsule().fill(Color.mark(filament: color, in: scheme))
                        .frame(width: max(space.size.width * Double(progress) / 100, 6))
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
        }
    }

    /// The activity on the Lock Screen.
    public struct LivePrintView: View {
        let print: LivePrint
        let date: Date
        /// The end time is over, and the app did not read the printer since then.
        let isStale: Bool

        public init(print: LivePrint, date: Date, isStale: Bool) {
            self.print = print
            self.date = date
            self.isStale = isStale
        }

        public var body: some View {
            HStack(spacing: Space.regular) {
                LayerStack(progress: print.progress, color: print.color, size: 64)
                VStack(alignment: .leading, spacing: Space.tiny) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(print.job).font(.headline).lineLimit(1)
                        Spacer(minLength: Space.small)
                        Text("\(print.progress)%").font(.title2.bold()).monospacedDigit()
                    }
                    ProgressBar(progress: print.progress, color: print.color)
                    HStack {
                        Text(isStale ? L("Open the app to see the result") : print.headline)
                            .foregroundStyle(print.phase == .paused || print.phase == .failed ? .orange : .primary)
                        Spacer(minLength: Space.small)
                        Text(print.printerName).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .font(.subheadline)
                    if isStale {
                        Text(L("Last update: %1", Words.time(date))).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(Space.regular)
            .accessibilityElement(children: .combine)
        }
    }

    /// What a widget shows.
    public enum WidgetContent: Equatable, Sendable {
        case noSession, noAnswer
        case printers([PrinterSnapshot], covers: [Int: Data])
    }

    /// One printer in the small widget.
    struct SmallPrinterView: View {
        let snapshot: PrinterSnapshot
        let cover: Data?
        let date: Date

        var body: some View {
            let print = LivePrint(snapshot, now: date)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top) {
                    PrinterCover(snapshot: snapshot, cover: cover, size: 62)
                    Spacer(minLength: 0)
                    if let print, print.isActive {
                        Text("\(print.progress)%").font(.title2.bold()).monospacedDigit()
                    }
                }
                Spacer(minLength: 0)
                Text(print?.job ?? snapshot.printer.name).font(.headline).lineLimit(1)
                Text(snapshot.widgetText(date)).font(.subheadline)
                    .foregroundStyle(snapshot.status.needsUser ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .lineLimit(1).minimumScaleFactor(0.8)
                if let print, print.isActive {
                    ProgressBar(progress: print.progress, color: print.color).padding(.top, 3)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    /// The picture of the print: gray above the last layer.
    struct PrinterCover: View {
        let snapshot: PrinterSnapshot
        let cover: Data?
        let size: Double

        var part: Double {
            snapshot.status.phase == .finished ? 1 : min(max((snapshot.status.progress ?? 0) / 100, 0), 1)
        }

        var body: some View {
            if let image = cover.flatMap({ Image(data: $0) }) {
                ZStack {
                    image.resizable().scaledToFit().grayscale(1).opacity(0.35)
                    image.resizable().scaledToFit()
                        .mask(alignment: .bottom) { Rectangle().frame(height: size * part) }
                }
                .frame(width: size, height: size)
                .accessibilityHidden(true)
            } else if snapshot.status.phase.hasPrint || snapshot.status.phase == .finished {
                LayerStack(progress: Int(part * 100), color: snapshot.status.activeColor, size: size)
            } else {
                IconView(.printers).font(.system(size: size * 0.5)).foregroundStyle(.secondary)
                    .frame(width: size, height: size)
            }
        }
    }

    struct MediumPrintersView: View {
        let printers: [PrinterSnapshot]
        let covers: [Int: Data]
        let date: Date

        var body: some View {
            VStack(spacing: Space.small) {
                ForEach(printers.prefix(2)) { snapshot in
                    if let url = PrinterLink.url(snapshot.id) {
                        // Without a color of its own, the text of a link is blue.
                        Link(destination: url) { row(snapshot).foregroundStyle(Color.app(.text)) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }

        func row(_ snapshot: PrinterSnapshot) -> some View {
            let print = LivePrint(snapshot, now: date)
            return HStack(spacing: Space.medium) {
                PrinterCover(snapshot: snapshot, cover: covers[snapshot.id], size: 54)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(print?.job ?? snapshot.printer.name).font(.headline).lineLimit(1)
                        Spacer(minLength: Space.small)
                        if let print, print.isActive {
                            Text("\(print.progress)%").font(.headline).monospacedDigit()
                        }
                    }
                    if let print, print.isActive {
                        ProgressBar(progress: print.progress, color: print.color)
                    }
                    HStack {
                        Text(snapshot.widgetText(date))
                            .foregroundStyle(
                                snapshot.status
                                    .needsUser ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary),
                            )
                        Spacer(minLength: Space.small)
                        if print != nil {
                            Text(snapshot.printer.name).foregroundStyle(.secondary)
                        }
                    }
                    .font(.subheadline).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    struct WidgetNote: View {
        let text: String

        var body: some View {
            VStack(spacing: Space.small) {
                IconView(.printers).font(.title2).foregroundStyle(.secondary)
                Text(text).font(.subheadline).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    extension PrinterSnapshot {
        func widgetText(_ date: Date) -> String {
            status.endText(from: date) ?? status.word
        }
    }

    extension WidgetContent {
        /// The reason for an empty widget.
        var note: String? {
            switch self {
            case .noSession: L("Open Layerbay and connect to your server first.")
            case .noAnswer: L("The server does not answer.")
            case let .printers(list, _): list.isEmpty ? L("No printers") : nil
            }
        }

        var printers: [PrinterSnapshot] {
            if case let .printers(list, _) = self { list } else { [] }
        }

        var covers: [Int: Data] {
            if case let .printers(_, covers) = self { covers } else { [:] }
        }
    }
#endif
