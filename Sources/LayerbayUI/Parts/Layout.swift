import LayerbayDesign
import SwiftUI

public extension View {
    /// A column in the middle of the screen that is not wider than this.
    /// Skip gives a view its largest width even when the screen is less wide, so Android measures the space first.
    func readable(_ width: Double) -> some View {
        #if os(Android)
            modifier(ReadableWidth(width: width))
        #else
            frame(maxWidth: width).frame(maxWidth: .infinity)
        #endif
    }
}

extension View {
    /// The empty parts of a view take a touch too. Android does this without a modifier, and Skip has none for it.
    func wholeArea() -> some View {
        #if os(Android)
            self
        #else
            contentShape(Rectangle())
        #endif
    }

    /// The largest number of lines. With an accessibility text size, the text has all the lines that it needs.
    func lines(_ count: Int) -> some View {
        modifier(LineCount(count: count))
    }
}

struct LineCount: ViewModifier {
    #if !os(Android)
        @Environment(\.dynamicTypeSize) var textSize
    #endif
    let count: Int

    func body(content: Content) -> some View {
        #if os(Android)
            content.lineLimit(AndroidText.isLarge ? nil : count)
        #else
            content.lineLimit(textSize.isAccessibilitySize ? nil : count)
        #endif
    }
}

extension RoundedRectangle {
    /// The outline of the selected item. Android draws a thin line for the width 0, so the color goes away too.
    func selectionStroke(_ isSelected: Bool) -> some View {
        stroke(isSelected ? Color.app(.accent) : Color.clear, lineWidth: isSelected ? 2 : 0)
    }
}

/// Cells next to each other, as many as the width permits.
/// Skip draws no grid that has a neighbor in its scroll view, so Android makes rows.
/// A phone has `androidColumns` cells in a row, and a tablet has more.
@MainActor func cellGrid<Item: Identifiable>(
    _ items: [Item], minimum: Double, spacing: Double, androidColumns: Int = 1,
    @ViewBuilder cell: @escaping (Item) -> some View,
) -> some View {
    #if os(Android)
        CellRows(items: items, minimum: minimum, spacing: spacing, phoneColumns: androidColumns, cell: cell)
    #else
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: minimum), spacing: spacing, alignment: .top)],
            spacing: spacing,
        ) {
            ForEach(items) { cell($0) }
        }
    #endif
}

/// The number of cells in a row on Android. A window that is less wide than a tablet has the number for a phone.
func columnCount(width: Double, minimum: Double, spacing: Double, phone: Int) -> Int {
    guard width >= 560 else { return phone }
    return max(phone, Int((width + spacing) / (minimum + spacing)))
}

#if os(Android)
    /// Limits the width only when the space is wider than the limit.
    struct ReadableWidth: ViewModifier {
        let width: Double
        @State var space = 0.0

        func body(content: Content) -> some View {
            content
                .frame(maxWidth: space > width ? width : .infinity)
                .frame(maxWidth: .infinity)
                .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { space = $0 }
        }
    }

    struct CellRows<Item: Identifiable, Cell: View>: View {
        let items: [Item]
        let minimum: Double
        let spacing: Double
        let phoneColumns: Int
        let cell: (Item) -> Cell
        @State var width = 0.0

        var columns: Int {
            columnCount(width: width, minimum: minimum, spacing: spacing, phone: phoneColumns)
        }

        var body: some View {
            VStack(spacing: spacing) {
                ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
                    HStack(alignment: .top, spacing: spacing) {
                        ForEach(0 ..< columns, id: \.self) { column in
                            if start + column < items.count {
                                cell(items[start + column]).frame(maxWidth: .infinity)
                            } else {
                                Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                            }
                        }
                    }
                }
                // The rows of a different width are new rows.
                .id(columns)
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { width = $0 }
        }
    }
#endif
