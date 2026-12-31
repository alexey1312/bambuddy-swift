#if os(macOS)
    import BambuddyAPI
    @testable import BambuddyCore
    import BambuddyDemo
    import Foundation
    @testable import LayerbayUI
    import SwiftUI
    import Testing

    /// The controls around the drawing. The drawing itself is in `LayerPictureTests`.
    extension ScreenTests {
        private func wait(_ isDone: () -> Bool) async throws {
            for _ in 0 ..< 500 where !isDone() {
                try await Task.sleep(for: .milliseconds(20))
            }
            try #require(isDone())
        }

        @Test func layers() async throws {
            let main = try #require(try await demo().main)
            main.send(.selectSection(.models))
            try await wait { main.library.state.hasLoaded }
            main.library.send(.openFile(207))
            main.library.send(.openLayers)
            let store = Store.of(main.layers)
            try await wait { main.layers.state.phase == .ready }
            try await draw("layers-phone", Self.phone, LayersView(store: store))
            try await draw("layers-pad", CGSize(width: 1194, height: 834), LayersView(store: store))
            main.layers.send(.toggleKind(.support))
            main.layers.send(.showFirstLayer)
            try await draw("layers-phone-first", Self.phone, LayersView(store: store))
            main.layers.send(.close)
            try await wait { main.layers.state.file == nil }
        }

        @Test func layersWait() async throws {
            let address = try #require(ServerAddress("bambuddy.local:8000"))
            var state = LayersState()
            state.file = .init(origin: .library, source: .file(207), name: "Tray")
            state.received = 12_400_000
            state.total = 30_000_000
            state.phase = .loading
            for (name, phase) in [("loading", LayersState.Phase.loading), ("failed", .failed)] {
                state.phase = phase
                if phase == .failed {
                    state.error = UserError(.noLayers)
                }
                let model = LayersModel(
                    client: BambuddyClient(address: address, credential: Credential.none, transport: DemoServer()),
                    state: state,
                )
                try await draw("layers-\(name)", Self.phone, LayersView(store: Store.of(model)))
            }
        }

        @Test func sliceSettings() async throws {
            let main = try #require(try await demo().main)
            main.send(.selectSection(.models))
            try await wait { main.library.state.hasLoaded }
            main.library.send(.openFile(204))
            main.library.send(.slice)
            let importer = main.importer
            try await wait { importer.state.hasSlicer == true }
            importer.send(.slice)
            try await wait { importer.state.slice?.canSlice == true && importer.state.slice?.isReadingValues == false }
            importer.send(.setFileSettings(false))
            importer.send(.setSetting(.infill, 25))
            importer.send(.setSupports(.tree))
            try await draw(
                "slice-settings", CGSize(width: 480, height: 1300),
                ImportView(store: Store.of(importer), images: main.images),
            )
        }
    }
#endif
