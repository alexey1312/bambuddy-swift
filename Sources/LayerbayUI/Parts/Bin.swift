import BambuddyAPI
import BambuddyCore
import LayerbayDesign
import SwiftUI

/// A model in a bin. A file without a picture is a block of printed layers.
struct BinItem: Identifiable, Equatable {
    let id: String
    let picture: ImageLibrary.Picture?
    /// A large file makes a high block. From 0 to 1.
    var bulk = 0.5
}

/// An open bin of a workshop with models in it. The tray of a virtual printer and the folders use it.
struct Bin: View {
    let items: [BinItem]
    let images: ImageLibrary
    let size: Double
    /// The number of models that find a place next to each other.
    var limit = 4
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var shown: [BinItem] {
        Array(items.prefix(limit))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // The back wall, seen from above.
            RoundedRectangle(cornerRadius: size * 0.12).fill(Color.app(.well))
                .frame(height: size * 0.62)
                .padding(.horizontal, size * 0.1)
                .padding(.bottom, size * 0.2)
            HStack(alignment: .bottom, spacing: -size * 0.1) {
                ForEach(shown) { item in
                    FallingModel(item: item, images: images, size: size * 0.82, place: place(of: item))
                }
            }
            .padding(.bottom, size * 0.17)
            front
        }
        .frame(maxWidth: .infinity)
        .frame(height: size * 1.12, alignment: .bottom)
        .animation(reduceMotion ? nil : .spring(duration: Motion.roll, bounce: 0.2), value: items)
        .accessibilityHidden(true)
    }

    /// The front wall hides the feet of the models, so they stand in the bin.
    var front: some View {
        RoundedRectangle(cornerRadius: size * 0.1).fill(Color.app(.divider))
            .frame(height: size * 0.34)
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: size * 0.05).fill(Color.app(.muted).opacity(0.35))
                    .frame(height: max(size * 0.045, 2))
            }
            .overlay {
                // The handle.
                Capsule().fill(Color.app(.well)).frame(width: size * 0.5, height: size * 0.1)
            }
            .clipShape(RoundedRectangle(cornerRadius: size * 0.1))
    }

    func place(of item: BinItem) -> Int {
        shown.firstIndex(of: item) ?? 0
    }
}

/// A model falls into the bin one time, when it appears.
struct FallingModel: View {
    let item: BinItem
    let images: ImageLibrary
    let size: Double
    let place: Int
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var hasLanded = false

    /// The models do not stand in a straight line.
    var tilt: Double {
        [-4.0, 3.0, -2.0, 5.0][place % 4]
    }

    var body: some View {
        Group {
            if let picture = item.picture {
                PrintPicture(picture, images: images, size: size)
            } else {
                LayerBlock(bulk: item.bulk, size: size).frame(width: size, height: size, alignment: .bottom)
            }
        }
        .rotationEffect(.degrees(hasLanded ? tilt : tilt * 5))
        .offset(y: hasLanded ? 0 : -size * 0.9)
        .opacity(hasLanded ? 1 : 0)
        .onAppear {
            withAnimation(
                reduceMotion ? nil : .spring(duration: Motion.roll * 1.3, bounce: 0.35).delay(Double(place) * 0.09),
            ) { hasLanded = true }
        }
    }
}

/// A block of printed layers for a file that has no picture yet.
struct LayerBlock: View {
    let bulk: Double
    let size: Double

    var count: Int {
        6 + Int(min(max(bulk, 0), 1) * 6)
    }

    var body: some View {
        VStack(spacing: size * 0.012) {
            ForEach(0 ..< count, id: \.self) { index in
                Capsule().fill(Color.app(.accent).opacity(index % 2 == 0 ? 0.9 : 0.7))
                    .frame(width: size * (index % 3 == 0 ? 0.72 : 0.7), height: size * 0.06)
            }
        }
        .padding(.bottom, size * 0.06)
    }
}
