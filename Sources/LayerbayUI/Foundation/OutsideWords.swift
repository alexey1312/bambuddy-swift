#if os(iOS) || os(macOS)
    import AppIntents
    import BambuddyCore
    import SwiftUI

    /// The words for the menu of the icon.
    public extension IconMenuItem {
        var title: String {
            switch kind {
            case .print: L("Current print")
            case .scan: L("Scan a spool")
            case .queue: L("Queue")
            case .sendFile: L("Send a file")
            case .icon: L("App icon")
            }
        }

        /// A symbol of the system. The menu cannot show a picture of the app.
        var symbol: String {
            switch kind {
            case .print: "cube"
            case .scan: "qrcode.viewfinder"
            case .queue: "list.bullet"
            case .sendFile: "square.and.arrow.up"
            case .icon: "paintpalette"
            }
        }
    }

    /// What a view shows, for a request such as "pause this printer".
    public enum ScreenItem: Hashable, Sendable {
        case printer(Int), model(Int)
    }

    public extension EnvironmentValues {
        /// The app gives the identifiers, because its actions own the entities.
        @Entry var screenEntity: (@Sendable (ScreenItem) -> EntityIdentifier)?
    }

    extension View {
        /// Tells the system what this view shows.
        func shows(_ item: ScreenItem?) -> some View {
            modifier(ScreenItemMark(item: item))
        }
    }

    struct ScreenItemMark: ViewModifier {
        let item: ScreenItem?
        @Environment(\.screenEntity) var screenEntity

        func body(content: Content) -> some View {
            if #available(iOS 18.4, macOS 15.4, *) {
                content.appEntityIdentifier(item.flatMap { screenEntity?($0) })
            } else {
                content
            }
        }
    }
#endif
