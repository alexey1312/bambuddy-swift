import BambuddyAPI
import BambuddyCore
import LayerbayDesign
import SwiftUI

/// A fan that turns as fast as the real one.
struct FanWheel: View {
    /// From 0 to 100.
    let speed: Int
    let size: Double
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.2).fill(Color.app(.well))
            FanBlades(turn: speed > 0 && !reduceMotion ? 60 / Double(speed) : nil, size: size * 0.84)
                // A new speed needs a new endless animation.
                .id(speed)
            Circle().fill(Color.app(.base)).frame(width: size * 0.24, height: size * 0.24)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct FanBlades: View {
    /// The seconds for one turn; nil for a fan that stands still.
    let turn: Double?
    let size: Double
    @State var angle = 0.0

    var body: some View {
        ZStack {
            ForEach(0 ..< 5, id: \.self) { index in
                Capsule().fill(Color.app(turn == nil ? .muted : .accent))
                    .frame(width: size * 0.24, height: size * 0.44)
                    .rotationEffect(.degrees(28))
                    .offset(y: -size * 0.25)
                    .rotationEffect(.degrees(Double(index) * 72))
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(angle))
        .onAppear {
            guard let turn else { return }
            withAnimation(.linear(duration: turn).repeatForever(autoreverses: false)) { angle = 360 }
        }
    }
}

/// The way of the filament from its spool to the nozzle.
struct FilamentRoute: View {
    enum Position: Equatable {
        case spool, moving, nozzle
    }

    let slot: FilamentSlot
    let position: Position
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var isFar = false

    static let tube = 128.0

    var length: Double {
        switch position {
        case .spool: 0.12
        case .moving: isFar ? 0.92 : 0.12
        case .nozzle: 1
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            SpoolRing(
                color: slot.isEmpty ? nil : slot.color,
                part: slot.isEmpty ? 0 : slot.remaining.map { Double($0) / 100 },
                size: 96, isTurning: position == .moving,
            )
            ZStack(alignment: .leading) {
                Capsule().fill(Color.app(.well)).frame(width: Self.tube, height: 14)
                Capsule().fill(Color(filament: slot.isEmpty ? nil : slot.color))
                    .frame(width: Self.tube * length, height: 6)
            }
            NozzleHead(color: position == .nozzle && !slot.isEmpty ? slot.color : nil)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.regular)
        .animation(reduceMotion ? nil : .spring(duration: Motion.grow), value: position)
        .onAppear { travel() }
        .onChange(of: position) { _, _ in travel() }
        .accessibilityHidden(true)
    }

    func travel() {
        guard position == .moving, !reduceMotion else {
            isFar = false
            return
        }
        withAnimation(.easeInOut(duration: Motion.sweep).repeatForever(autoreverses: true)) { isFar = true }
    }
}

/// The print head from the side, with a drop of the filament that it holds.
struct NozzleHead: View {
    let color: String?

    var body: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 8).fill(Color.app(.muted)).frame(width: 52, height: 46)
                .overlay(alignment: .top) {
                    Capsule().fill(Color.app(.well)).frame(width: 28, height: 6).padding(.top, Space.small)
                }
            RoundedRectangle(cornerRadius: 2).fill(Color(filament: "D9A441")).frame(width: 18, height: 12)
            Circle().fill(color.map { Color(filament: $0) } ?? Color.clear).frame(width: 10, height: 10)
        }
    }
}

/// Warm air goes up through the spools.
struct WarmAir: View {
    let isOn: Bool
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var isUp = false

    var body: some View {
        HStack(alignment: .bottom, spacing: Space.small) {
            ForEach(0 ..< 4, id: \.self) { index in
                Capsule().fill(Color.app(isOn ? .warning : .divider))
                    .frame(width: 5, height: isUp == (index % 2 == 0) ? 28 : 14)
                    .opacity(isUp == (index % 2 == 0) ? 1 : 0.45)
            }
        }
        .frame(width: 52, height: 32, alignment: .bottom)
        .onAppear { rise() }
        .onChange(of: isOn) { _, _ in rise() }
        .accessibilityHidden(true)
    }

    func rise() {
        guard isOn, !reduceMotion else {
            isUp = false
            return
        }
        withAnimation(.easeInOut(duration: Motion.sweep).repeatForever(autoreverses: true)) { isUp = true }
    }
}

/// The plate from above. A number stands where the object is.
struct PlateMap: View {
    let objects: [PrintObject]
    let selected: [Int]
    let size: Double
    let onSelect: (Int) -> Void

    /// All objects with their place, or nothing: a part of the map would mislead.
    var places: [(object: PrintObject, x: Double, y: Double)] {
        let points = objects.compactMap { object in
            object.x.flatMap { x in object.y.map { (object: object, x: x, y: $0) } }
        }
        guard points.count == objects.count, let left = points.map(\.x).min(), let right = points.map(\.x).max(),
              let front = points.map(\.y).min(), let back = points.map(\.y).max()
        else { return [] }
        // One scale for both axes keeps the shape of the plate.
        let span = max(right - left, back - front, 1)
        let room = size - 96
        return points.map { point in
            (
                point.object, (point.x - (left + right) / 2) / span * room,
                // The front of the plate is at the bottom.
                -(point.y - (front + back) / 2) / span * room,
            )
        }
    }

    var body: some View {
        if !places.isEmpty {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.large).fill(Color(filament: "CDB58A"))
                RoundedRectangle(cornerRadius: Radius.medium).stroke(Color.white.opacity(0.5), lineWidth: 1)
                    .padding(Space.medium)
                ForEach(places, id: \.object.id) { place in
                    marker(place.object).offset(x: place.x, y: place.y)
                }
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity)
        }
    }

    func marker(_ object: PrintObject) -> some View {
        let isSelected = selected.contains(object.id)
        return Button { onSelect(object.id) } label: {
            Text(String((objects.firstIndex(of: object) ?? 0) + 1)).role(.heading)
                .strikethrough(object.isSkipped)
                .frame(width: 56, height: 56)
                .background(Color.app(isSelected ? .dangerTint : .base))
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                .overlay { RoundedRectangle(cornerRadius: Radius.medium).selectionStroke(isSelected) }
                .opacity(object.isSkipped ? 0.4 : 1)
        }
        .pressable()
        .disabled(object.isSkipped)
        .accessibilityLabel(Text(object.name))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
