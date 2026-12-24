#if os(iOS) || os(macOS)
    import BambuddyAPI
    import BambuddyCore
    import ImageIO
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI
    import UniformTypeIdentifiers
    import WidgetKit

    public struct PrintersEntry: TimelineEntry {
        public let date: Date
        public let language: Language
        public let content: WidgetContent
    }

    struct PrintersProvider: TimelineProvider {
        /// The system decides about the real time.
        static let interval = 15.0 * 60

        var services: AppServices {
            AppServices(store: KeychainSessionStore(), preferences: KeychainPreferenceStore())
        }

        func placeholder(in _: Context) -> PrintersEntry {
            .example
        }

        func getSnapshot(in context: Context, completion: @escaping @Sendable (PrintersEntry) -> Void) {
            if context.isPreview {
                completion(.example)
                return
            }
            let services = services
            Task { await completion(Self.read(services)) }
        }

        func getTimeline(in _: Context, completion: @escaping @Sendable (Timeline<PrintersEntry>) -> Void) {
            let services = services
            Task {
                let entry = await Self.read(services)
                // Read again directly after the first print ends.
                let ends = entry.content.printers.compactMap { LivePrint($0, now: entry.date)?.end }
                let next = min(ends.min()?.addingTimeInterval(60) ?? .distantFuture, entry.date + Self.interval)
                completion(Timeline(entries: [entry], policy: .after(max(next, entry.date + 60))))
            }
        }

        static func read(_ services: AppServices) async -> PrintersEntry {
            let language = services.preferences.loadLanguage()
            let content: WidgetContent
            switch await PrinterReader.read(services) {
            case .failure(.noSession): content = .noSession
            case .failure(.noAnswer): content = .noAnswer
            case let .success(printers):
                var covers: [Int: Data] = [:]
                for snapshot in printers.prefix(2) where LivePrint(snapshot, now: Date()) != nil {
                    covers[snapshot.id] = await PrinterReader.cover(of: snapshot.id, services).flatMap(small)
                }
                content = .printers(printers, covers: covers)
            }
            return PrintersEntry(date: Date(), language: language, content: content)
        }

        /// A widget has little memory, so it keeps a small picture only.
        static func small(_ data: Data) -> Data? {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 220,
            ]
            let result = NSMutableData()
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  let target = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil)
            else { return nil }
            CGImageDestinationAddImage(target, image, nil)
            return CGImageDestinationFinalize(target) ? result as Data : nil
        }
    }

    public extension PrintersEntry {
        /// The gallery of the system shows this print.
        static var example: PrintersEntry {
            var status = PrinterStatus()
            status.phase = .printing
            status.jobName = "Spiral vase"
            status.progress = 62
            status.remainingMinutes = 84
            status.external = [FilamentSlot(id: 254, material: "PLA", color: "22B69E")]
            status.activeSlot = 254
            let printer = Printer(id: 1, name: "X1C")
            return PrintersEntry(
                date: Date(), language: .system,
                content: .printers([PrinterSnapshot(printer: printer, status: status)], covers: [:]),
            )
        }
    }

    public struct PrintersWidgetView: View {
        let entry: PrintersEntry
        let family: WidgetFamily

        public init(entry: PrintersEntry, family: WidgetFamily) {
            self.entry = entry
            self.family = family
        }

        public var body: some View {
            content
                .language(entry.language)
                .widgetURL(entry.content.printers.first.flatMap { PrinterLink.url($0.id) })
        }

        @ViewBuilder var content: some View {
            #if os(iOS)
                switch family {
                case .accessoryCircular, .accessoryRectangular, .accessoryInline: accessory
                default: home
                }
            #else
                home
            #endif
        }

        @ViewBuilder var home: some View {
            if let note = entry.content.note {
                WidgetNote(text: note)
            } else if family == .systemMedium {
                MediumPrintersView(printers: entry.content.printers, covers: entry.content.covers, date: entry.date)
            } else if let first = entry.content.printers.first {
                SmallPrinterView(snapshot: first, cover: entry.content.covers[first.id], date: entry.date)
            }
        }

        #if os(iOS)
            @ViewBuilder var accessory: some View {
                let first = entry.content.printers.first
                let print = first.flatMap { LivePrint($0, now: entry.date) }
                switch family {
                case .accessoryCircular:
                    Gauge(value: Double(print?.progress ?? 0), in: 0 ... 100) {
                        IconView(.printers)
                    } currentValueLabel: {
                        if let print {
                            Text("\(print.progress)")
                        } else {
                            IconView(.printers)
                        }
                    }
                    .gaugeStyle(.accessoryCircular)
                case .accessoryInline:
                    Text(print.map { "\($0.progress)% · \($0.headline)" } ?? first?.status.word ?? Product.name)
                default:
                    VStack(alignment: .leading, spacing: 2) {
                        Text(print?.job ?? first?.printer.name ?? Product.name).font(.headline).lineLimit(1)
                        Text(first?.widgetText(entry.date) ?? entry.content.note ?? "").font(.caption).lineLimit(2)
                        if let print {
                            Gauge(value: Double(print.progress), in: 0 ... 100) { EmptyView() }
                                .gaugeStyle(.accessoryLinearCapacity)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        #endif
    }

    /// Reads the size of the widget from the system.
    struct SizedWidgetView: View {
        let entry: PrintersEntry
        @Environment(\.widgetFamily) var family

        var body: some View {
            PrintersWidgetView(entry: entry, family: family)
                .containerBackground(for: .widget) { Color.app(.base) }
        }
    }

    public struct PrintersWidget: Widget {
        public init() {}

        var families: [WidgetFamily] {
            #if os(iOS)
                [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline]
            #else
                [.systemSmall, .systemMedium]
            #endif
        }

        public var body: some WidgetConfiguration {
            StaticConfiguration(kind: "printers", provider: PrintersProvider()) { SizedWidgetView(entry: $0) }
                .configurationDisplayName(Text(L("Printers")))
                .description(Text(L("The progress and the end time of your prints.")))
                .supportedFamilies(families)
        }
    }
#endif
