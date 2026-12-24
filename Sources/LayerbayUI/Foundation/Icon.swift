import SwiftUI

/// The icons of the app. Apple platforms use SF Symbols; Android uses the drawings of the asset catalog.
public enum Icon: String, CaseIterable, Sendable {
    case printers, queue, archive, filament
    case chevron, down, up, more, warning, check, light, speed, pause, stop, play, clock
    case nozzle, bed, chamber, layers, server, repeatPrint, gear, heart, heartFilled, close, remove, camera, plate,
         minus, plus
    case globe, link, save, back, home, outside, slice
    case models, history
    case skip, move
    case power, care, video, expand, eye

    #if os(Android)
        public var image: Image {
            Image("icon_" + rawValue.lowercased(), bundle: .module)
        }
    #else
        public var image: Image {
            // Apple has no symbol of a 3D printer.
            self == .printers ? Image("printer3d", bundle: .module) : Image(systemName: symbol)
        }

        private var symbol: String {
            switch self {
            case .printers: "cube"
            case .queue: "list.bullet"
            case .archive: "archivebox"
            case .filament: "circle.circle"
            case .chevron: "chevron.right"
            case .down: "chevron.down"
            case .up: "chevron.up"
            case .more: "ellipsis"
            case .warning: "exclamationmark.triangle"
            case .check: "checkmark.circle"
            case .light: "lightbulb"
            case .speed: "gauge.with.dots.needle.67percent"
            case .pause: "pause.fill"
            case .stop: "stop.fill"
            case .play: "play.fill"
            case .clock: "clock"
            case .nozzle: "flame"
            case .bed: "square.stack.3d.down.right"
            case .chamber: "thermometer.medium"
            case .layers: "square.3.layers.3d"
            case .server: "server.rack"
            case .repeatPrint: "arrow.clockwise"
            case .gear: "gearshape"
            case .heart: "heart"
            case .heartFilled: "heart.fill"
            case .close: "xmark"
            case .remove: "trash"
            case .camera: "video"
            case .plate: "square.dashed"
            case .minus: "minus"
            case .plus: "plus"
            case .globe: "globe"
            case .link: "link"
            case .save: "square.and.arrow.down"
            case .back: "chevron.left"
            case .home: "house"
            case .outside: "arrow.up.right.square"
            case .slice: "square.3.layers.3d.down.right"
            case .models: "cube"
            case .history: "clock.arrow.circlepath"
            case .skip: "rectangle.slash"
            case .move: "arrow.up.and.down.and.arrow.left.and.right"
            case .power: "powerplug"
            case .care: "wrench.adjustable"
            case .video: "play.rectangle"
            case .eye: "eye"
            case .expand: "arrow.up.left.and.arrow.down.right"
            }
        }
    #endif
}

public extension Icon {
    /// The icon of a button in a bar.
    var bar: some View {
        drawing(24)
    }

    /// The icon of a tab. Skip shows it 1.5 times as large.
    var tab: some View {
        drawing(16)
    }

    /// The icon of a row in the sidebar. A sidebar of the iPad does not show a symbol from a package, so it gets a
    /// drawing.
    @ViewBuilder var row: some View {
        if self == .printers {
            image.renderingMode(.template).resizable().scaledToFit().frame(width: 20, height: 20)
        } else {
            image
        }
    }

    /// Android draws an image of the catalog in the size of its file, so it needs a frame.
    internal func drawing(_ size: Double) -> some View {
        #if os(Android)
            image.renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
        #else
            image
        #endif
    }
}

/// An icon that is as large as the text next to it.
public struct IconView: View {
    let icon: Icon

    public init(_ icon: Icon) {
        self.icon = icon
    }

    public var body: some View {
        #if os(Android)
            icon.drawing(20).accessibilityHidden(true)
        #else
            icon.image.accessibilityHidden(true)
        #endif
    }
}
