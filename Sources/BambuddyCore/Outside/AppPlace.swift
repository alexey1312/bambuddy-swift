/// A place that the system opens from outside: the menu of the icon, the search of the phone or Siri.
/// No place sends a command to a printer.
public enum AppPlace: Codable, Equatable, Sendable {
    case queue, scan, sendFile
    /// The page with the icons of the app.
    case icon
    /// A file of the library.
    case model(id: Int)

    /// The place is one item of one server.
    var isItem: Bool {
        if case .model = self { true } else { false }
    }
}

/// One line of the menu that a long press on the icon shows.
public struct IconMenuItem: Equatable, Sendable {
    public enum Kind: String, Sendable {
        case print, scan, queue, sendFile, icon
    }

    public var kind: Kind
    /// The printer of the current print.
    public var printer: Int?
    public var job: String?

    public init(kind: Kind, printer: Int? = nil, job: String? = nil) {
        self.kind = kind
        self.printer = printer
        self.job = job
    }

    /// The system shows four items at most, so the choice of the icon gives its place to a print.
    public static func items(_ printers: [PrinterSnapshot], hasIcons: Bool = false) -> [IconMenuItem] {
        let current = printers.sorted(by: PrinterSnapshot.comesBefore).first(where: \.status.phase.hasPrint)
        let print = current.map {
            IconMenuItem(kind: .print, printer: $0.id, job: $0.status.jobName ?? $0.printer.name)
        }
        let screens: [IconMenuItem] = [.init(kind: .scan), .init(kind: .queue), .init(kind: .sendFile)]
        if let print {
            return [print] + screens
        }
        return hasIcons ? screens + [.init(kind: .icon)] : screens
    }

    /// nil when the item has no printer.
    public var action: AppAction? {
        switch kind {
        case .print: printer.map(AppAction.openPrinter)
        case .scan: .openPlace(.scan)
        case .queue: .openPlace(.queue)
        case .sendFile: .openPlace(.sendFile)
        case .icon: .openPlace(.icon)
        }
    }
}
