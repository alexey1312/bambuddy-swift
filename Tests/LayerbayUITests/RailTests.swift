#if os(macOS)
    import CoreGraphics
    @testable import LayerbayUI
    import Testing

    @Suite("The slider for the layers")
    struct RailTests {
        private let track = RailTrack(count: 101, height: 536)

        @Test("The first layer is at the bottom, and each place gives its layer back")
        func places() {
            #expect(track.place(of: 1) == 518)
            #expect(track.place(of: 101) == 18)
            #expect(track.layer(at: track.place(of: 42)) == 42)
            #expect(track.layer(at: -50) == 101)
            #expect(track.layer(at: 900) == 1)
        }

        @Test("A movement starts from the selected layer, and to the left it is slower")
        func drag() {
            var drag = RailDrag(start: CGPoint(x: 80, y: 500), layer: 50)
            drag.move(to: CGPoint(x: 80, y: 502), track)
            #expect(drag.isTap)
            drag.move(to: CGPoint(x: 80, y: 450), track)
            #expect(!drag.isTap)
            #expect(abs(drag.layer - 60) < 0.001)
            drag.move(to: CGPoint(x: 10, y: 450), track)
            drag.move(to: CGPoint(x: 10, y: 400), track)
            #expect(drag.isFine)
            #expect(abs(drag.layer - 61.8) < 0.001)
        }

        @Test("One layer has one place")
        func one() {
            let track = RailTrack(count: 1, height: 300)
            #expect(track.layer(at: 10) == 1)
            #expect(track.move(1, by: -200, isFine: false) == 1)
        }
    }
#endif
