import LayerbayDesign
import SwiftUI
#if os(Android)
    import SkipFuse
#endif

/// The line where a foldable phone folds, with the space that a control keeps from it.
struct Fold: Equatable {
    var frame: CGRect
    /// The phone is partly open. A flat phone has the same line, and content can cross it.
    var isActive: Bool

    var isVertical: Bool {
        frame.height > frame.width
    }

    func moved(from origin: CGPoint) -> Fold {
        Fold(frame: frame.offsetBy(dx: -origin.x, dy: -origin.y), isActive: isActive)
    }
}

/// The place that a view has, and the fold in its own coordinates.
struct WindowShape: Equatable {
    // A list and its detail need this width.
    #if os(Android)
        static let wide = 600.0
    #else
        static let wide = 760.0
    #endif
    static let low = 480.0
    static let list = 340.0
    /// A part next to the fold is not smaller than this.
    static let smallestWidth = 280.0
    static let smallestHeight = 150.0
    /// A page of this size, for example on a tablet on its side, has no room for the values below the camera.
    static let shallow = CGSize(width: 800, height: 640)

    /// A layout of two parts.
    enum Panes: Equatable {
        case column
        /// The camera is next to the values. The height is too small for both in one column.
        case low
        case sides(first: Double, gap: Double)
        case stacked(first: Double, gap: Double)
    }

    var size: CGSize
    var fold: Fold?

    var isLow: Bool {
        size.height < Self.low && size.width > size.height
    }

    /// The place of a vertical fold between two parts. It is the same for a flat phone, so a fold moves nothing.
    var sides: (first: Double, gap: Double)? {
        guard let fold, fold.isVertical, fold.frame.minX >= Self.smallestWidth,
              size.width - fold.frame.maxX >= Self.smallestWidth else { return nil }
        return (fold.frame.minX, fold.frame.width)
    }

    /// The layout of one page.
    var page: Panes {
        if let sides {
            return .sides(first: sides.first, gap: sides.gap)
        }
        if let fold, !fold.isVertical, fold.isActive, fold.frame.minY >= Self.smallestHeight,
           size.height - fold.frame.maxY >= Self.smallestHeight
        {
            return .stacked(first: fold.frame.minY, gap: fold.frame.height)
        }
        if isLow {
            return size.width >= Self.smallestWidth * 2 ? .low : .column
        }
        if size.width >= Self.shallow.width, size.height < Self.shallow.height {
            return .sides(first: (size.width / 2).rounded(), gap: 1)
        }
        return .column
    }

    /// A list is next to its detail.
    var isWide: Bool {
        sides != nil || (size.width >= Self.wide && !isLow)
    }
}

extension WindowShape {
    #if os(Android)
        @MainActor
        init(_ proxy: GeometryProxy) {
            self.init(proxy.frame(in: .global), fold: AndroidFold.shared.fold)
        }
    #else
        /// `drawn` is a fold for a picture, in the coordinates of the window.
        init(_ proxy: GeometryProxy, drawn: Fold? = nil) {
            var fold = drawn?.moved(from: proxy.frame(in: .global).origin)
            #if os(iOS)
                if #available(iOS 27.1, *), fold == nil {
                    fold = proxy.reservedRegions(kind: .division, options: .includeInactive).first
                        .map { Fold(frame: $0.frame, isActive: $0.isActive) }
                }
            #endif
            self.init(size: proxy.size, fold: fold)
        }
    #endif

    /// `frame` and `fold` are in the coordinates of the window.
    init(_ frame: CGRect, fold: Fold?) {
        self.init(size: frame.size, fold: fold?.moved(from: frame.origin))
    }
}

#if !os(Android)
    extension EnvironmentValues {
        /// The tests draw a fold on a computer that has none.
        @Entry var drawnFold: Fold?
    }
#endif

/// Tells the shape of a view. The view keeps its layout, so this changes nothing on a phone without a fold.
struct WindowReading: ViewModifier {
    let onChange: (WindowShape) -> Void
    #if os(Android)
        @State var frame = CGRect.zero

        func body(content: Content) -> some View {
            let fold = AndroidFold.shared.fold
            content
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { value in
                    frame = value
                    onChange(WindowShape(value, fold: AndroidFold.shared.fold))
                }
                .onChange(of: fold) { _, fold in
                    if frame != .zero {
                        onChange(WindowShape(frame, fold: fold))
                    }
                }
        }
    #else
        @Environment(\.drawnFold) var drawnFold

        func body(content: Content) -> some View {
            content.onGeometryChange(for: WindowShape.self) { [drawnFold] in
                WindowShape($0, drawn: drawnFold)
            } action: { onChange($0) }
        }
    #endif
}

extension View {
    func readsWindow(_ onChange: @escaping (WindowShape) -> Void) -> some View {
        modifier(WindowReading(onChange: onChange))
    }
}

/// Gives a layout of two parts the exact place of the fold. Use it only for such a layout.
struct WindowReader<Content: View>: View {
    @ViewBuilder let content: (WindowShape) -> Content
    #if !os(Android)
        @Environment(\.drawnFold) var drawnFold
    #endif

    var body: some View {
        GeometryReader { area in
            #if os(Android)
                content(WindowShape(area)).frame(width: area.size.width, height: area.size.height)
            #else
                content(WindowShape(area, drawn: drawnFold)).frame(width: area.size.width, height: area.size.height)
            #endif
        }
    }
}

/// Two parts next to each other. The fold is between them when the phone has one.
struct ListAndDetail<First: View, Second: View>: View {
    /// The width of the list when there is no fold.
    var width = WindowShape.list
    @ViewBuilder let first: First
    @ViewBuilder let second: Second

    var body: some View {
        WindowReader { shape in
            HStack(spacing: 0) {
                if let sides = shape.sides {
                    first.frame(width: sides.first)
                    Color.app(.group).frame(width: sides.gap)
                } else {
                    first.frame(width: width)
                    Divider()
                }
                second.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: Scroll position

/// The scroll positions of a section. They stay when a fold makes the lists again.
@MainActor
final class ScrollPlaces {
    var offsets: [String: Double] = [:]
}

extension View {
    /// Android has no such function in Skip: a list starts at its first line after a fold.
    @ViewBuilder func keepsScroll(_ key: String, in places: ScrollPlaces?) -> some View {
        #if os(iOS) || os(macOS)
            if let places {
                modifier(KeptScroll(key: key, places: places))
            } else {
                self
            }
        #else
            self
        #endif
    }
}

#if os(iOS) || os(macOS)
    struct KeptScroll: ViewModifier {
        let key: String
        let places: ScrollPlaces
        @State var position = ScrollPosition(edge: .top)
        @State var isRestored = false

        func body(content: Content) -> some View {
            content
                .scrollPosition($position)
                .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top
                } action: { _, y in
                    if isRestored {
                        places.offsets[key] = y
                    }
                }
                .task {
                    // The content has its height after the first layout.
                    try? await Task.sleep(for: .milliseconds(30))
                    if let y = places.offsets[key], y > 1 {
                        position.scrollTo(y: y)
                    }
                    try? await Task.sleep(for: .milliseconds(120))
                    isRestored = true
                }
        }
    }
#endif

// MARK: Android

#if os(Android)
    /// The fold from Jetpack WindowManager, in the coordinates of the window.
    @MainActor
    @Observable
    final class AndroidFold {
        static let shared = AndroidFold()
        /// The space that a control keeps from the fold, at each side.
        static let margin = 20.0
        private(set) var fold: Fold?

        func set(_ x: Double, _ y: Double, _ width: Double, _ height: Double, isActive: Bool) {
            let isVertical = height > width
            let line = CGRect(x: x, y: y, width: width, height: height)
            let new = Fold(
                frame: line.insetBy(dx: isVertical ? -Self.margin : 0, dy: isVertical ? 0 : -Self.margin),
                isActive: isActive,
            )
            if fold != new {
                fold = new
            }
        }

        func remove() {
            if fold != nil {
                fold = nil
            }
        }
    }

    /// An empty view that listens to the posture of the window.
    struct FoldListener: View {
        var body: some View {
            ComposeView {
                FoldComposer(
                    onFold: { x, y, width, height, isActive in
                        AndroidFold.shared.set(x, y, width, height, isActive: isActive)
                    },
                    onNone: { AndroidFold.shared.remove() },
                )
            }
            .frame(width: 0, height: 0)
        }
    }
#endif

#if SKIP
    import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
    import androidx.compose.runtime.Composable
    import androidx.compose.runtime.LaunchedEffect
    import androidx.compose.ui.platform.LocalDensity

    struct FoldComposer: ContentComposer {
        /// The bridge of Skip has no closures with more than five values.
        let onFold: (Double, Double, Double, Double, Bool) -> Void
        let onNone: () -> Void

        /// The bridge of Skip needs the word `@escaping`, and the automatic initializer does not have it.
        init(
            onFold: @escaping (Double, Double, Double, Double, Bool) -> Void, onNone: @escaping () -> Void,
        ) {
            self.onFold = onFold
            self.onNone = onNone
        }

        // The protocol of Skip has this name.
        // swiftlint:disable:next identifier_name
        @Composable func Compose(context: ComposeContext) {
            let hinge = currentWindowAdaptiveInfo().windowPosture.hingeList.firstOrNull()
            let density = LocalDensity.current.density
            LaunchedEffect(hinge, density) {
                if let hinge {
                    let line = hinge.bounds
                    onFold(
                        Double(line.left / density), Double(line.top / density),
                        Double(line.width / density), Double(line.height / density),
                        !hinge.isFlat,
                    )
                } else {
                    onNone()
                }
            }
        }
    }
#endif
