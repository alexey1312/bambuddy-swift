import BambuddyAPI
import BambuddyCore
import Foundation
import LayerbayDesign
import SwiftUI
#if canImport(UIKit) && !os(Android)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

public extension Image {
    /// An image from JPEG or PNG data. nil when the data is not an image.
    init?(data: Data) {
        #if canImport(AppKit) && !os(Android)
            guard let image = NSImage(data: data) else { return nil }
            self.init(nsImage: image)
        #else
            guard let image = UIImage(data: data) else { return nil }
            self.init(uiImage: image)
        #endif
    }
}

/// The camera of a printer. The camera works only while this view is visible.
public struct CameraView: View {
    let camera: CameraStore
    let isStream: Bool
    let rotation: Int
    let isOffline: Bool

    public init(_ model: CameraModel, printer: PrinterSnapshot, isStream: Bool) {
        camera = Store.of(model)
        self.isStream = isStream
        rotation = printer.printer.cameraRotation
        isOffline = printer.status.phase == .offline
    }

    public var body: some View {
        ground
            .frame(minWidth: 0, maxWidth: .infinity)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .background(Color(RGB(red: 0.106, green: 0.125, blue: 0.149)))
            .overlay { picture }
            .clipped()
            .overlay(alignment: .topLeading) {
                badge.padding(Space.medium)
            }
        #if !os(Android)
            .accessibilityElement(children: .ignore)
        #endif
            .accessibilityLabel(Text(L("Camera")))
            .onAppear { camera.send(.show(stream: isStream)) }
            .onDisappear { camera.send(.hide(stream: isStream)) }
    }

    /// A color also grows in height. On Android, a card then takes its height from the width of its text,
    /// and the camera loses its shape. A spacer in a row grows in width only.
    var ground: some View {
        #if os(Android)
            HStack(spacing: 0) { Spacer(minLength: 0) }
        #else
            Color.clear
        #endif
    }

    var picture: some View {
        ZStack {
            if let image = camera.state.image.flatMap({ Image(data: $0.bytes) }) {
                image.resizable().scaledToFill()
                    .rotationEffect(.degrees(Double(rotation)))
                    .opacity(isOffline ? 0.35 : 1)
            } else if camera.state.hasFailed {
                CameraNote(icon: .camera, text: L("No camera image"))
            } else {
                ProgressView().tint(Color.white)
            }
        }
    }

    @ViewBuilder var badge: some View {
        if isOffline {
            CameraNote(icon: .warning, text: L("Offline"))
        } else if camera.state.image != nil {
            if let age = camera.state.age {
                CameraNote(icon: .clock, text: L("%1 s ago", String(age)))
            } else if !camera.state.hasFailed {
                CameraNote(icon: nil, text: L("Live"))
            }
        }
    }
}

struct CameraNote: View {
    let icon: Icon?
    let text: String

    var body: some View {
        HStack(spacing: Space.tiny) {
            if let icon {
                IconView(icon)
            } else {
                Circle().fill(Color(filament: "57EDB7")).frame(width: 8, height: 8)
            }
            Text(text)
        }
        .role(.small, ink: Color.white)
        .padding(.horizontal, Space.small)
        .padding(.vertical, Space.tiny)
        .background(Color(filament: "11161D").opacity(0.9))
        .clipShape(Capsule())
    }
}

/// The picture of a print from the server.
public struct PrintPicture: View {
    let picture: ImageLibrary.Picture?
    let images: ImageLibrary
    /// The printed part. nil shows the complete picture.
    let part: Double?
    let size: Double
    /// A small light moves along the last layer while the printer works.
    let isLive: Bool
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var data: Data?
    @State var shown = 0.0
    @State var isRight = false

    public init(
        _ picture: ImageLibrary.Picture?, images: ImageLibrary, part: Double? = nil, size: Double, isLive: Bool = false,
    ) {
        self.isLive = isLive
        self.picture = picture
        self.images = images
        self.part = part
        self.size = size
        _data = State(initialValue: picture.flatMap { images.cached($0) })
    }

    public var body: some View {
        ZStack {
            if let image = data.flatMap({ Image(data: $0) }) {
                if let part {
                    image.resizable().scaledToFit().grayscale(1).opacity(0.4)
                    image.resizable().scaledToFit()
                        .mask(alignment: .bottom) {
                            Rectangle().frame(height: size * shown)
                        }
                    Rectangle().fill(Color.app(.text)).frame(width: size, height: 2)
                        .opacity(part < 1 ? 1 : 0)
                        .overlay {
                            if isLive, !reduceMotion {
                                light
                            }
                        }
                        .offset(y: size / 2 - size * shown)
                } else {
                    image.resizable().scaledToFit()
                }
            } else {
                IconView(.layers).role(.heading, .muted)
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            // The model grows to its real progress once. After that, only a new layer moves it.
            withAnimation(reduceMotion ? nil : .spring(duration: Motion.grow, bounce: 0.15)) { shown = part ?? 0 }
        }
        .onChange(of: part) { _, part in
            withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.layer)) { shown = part ?? 0 }
        }
        .accessibilityHidden(true)
        .task(id: picture) {
            guard let picture else { return }
            data = await images.load(picture)
        }
    }

    var light: some View {
        Circle().fill(Color(filament: "FFC46B")).frame(width: 7, height: 7)
            .shadow(color: Color(filament: "FF9A3D"), radius: 5)
            .offset(x: (isRight ? 0.36 : -0.36) * size)
            .animation(.easeInOut(duration: Motion.sweep).repeatForever(autoreverses: true), value: isRight)
            .onAppear { isRight = true }
    }
}

/// A spool from the side: the ring is as thick as the filament that is left.
public struct SpoolRing: View {
    let color: String?
    let part: Double?
    let size: Double
    /// The spool turns while the printer pulls its filament.
    let isTurning: Bool
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State var shown = 0.0
    @State var angle = 0.0

    public init(color: String?, part: Double?, size: Double, isTurning: Bool = false) {
        self.isTurning = isTurning
        self.color = color
        self.part = part
        self.size = size
    }

    public var body: some View {
        ZStack {
            Circle().fill(Color.app(.well))
            Circle().fill(Color(filament: color))
                .overlay {
                    // The shine of the wound filament makes the turn visible.
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(0), location: 0.3),
                            .init(color: Color.white.opacity(0.4), location: 0.5),
                            .init(color: Color.white.opacity(0), location: 0.7),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing,
                    )
                    .clipShape(Circle())
                    .rotationEffect(.degrees(angle))
                }
                .padding(size * 0.3 * (1 - shown))
            Circle().fill(Color.app(.base)).padding(size * 0.36)
            Circle().stroke(Color.app(.muted), lineWidth: 1)
            Circle().stroke(Color.app(.muted), lineWidth: 1).padding(size * 0.36)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: Motion.grow, bounce: 0.25)) { shown = part ?? 1 }
            turn()
        }
        .onChange(of: part) { _, part in
            withAnimation(reduceMotion ? nil : .easeOut(duration: Motion.roll)) { shown = part ?? 1 }
        }
        .onChange(of: isTurning) { _, _ in turn() }
    }

    func turn() {
        if isTurning, !reduceMotion {
            withAnimation(.linear(duration: Motion.turn).repeatForever(autoreverses: false)) { angle = 360 }
        } else {
            withAnimation(.easeOut(duration: Motion.roll)) { angle = 0 }
        }
    }
}
