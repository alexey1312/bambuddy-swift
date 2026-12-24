#if os(macOS)
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    @MainActor
    @Suite("Icons")
    struct IconTests {
        /// A symbol of the catalog without a drawing for a size is empty: the sidebar of an iPad uses the large one.
        @Test("The 3D printer has a drawing in each size", arguments: [Image.Scale.small, .medium, .large])
        func printer(scale: Image.Scale) throws {
            let renderer = ImageRenderer(content: Icon.printers.image.font(.largeTitle).imageScale(scale))
            let image = try #require(renderer.cgImage)
            let data = try #require(image.dataProvider?.data as Data?)
            #expect(data.contains { $0 != 0 })
        }
    }
#endif
