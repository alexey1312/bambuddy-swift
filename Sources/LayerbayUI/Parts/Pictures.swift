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
        ZStack {
            Color(RGB(red: 0.106, green: 0.125, blue: 0.149))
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
        .frame(minWidth: 0, maxWidth: .infinity)
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .clipped()
        .overlay(alignment: .topLeading) {
            badge.padding(Space.medium)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L("Camera")))
        .onAppear { camera.send(.show(stream: isStream)) }
        .onDisappear { camera.send(.hide(stream: isStream)) }
    }

    @ViewBuilder var badge: some View {
        if camera.state.image != nil {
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
    @State var data: Data?

    public init(_ picture: ImageLibrary.Picture?, images: ImageLibrary, part: Double? = nil, size: Double) {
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
                            Rectangle().frame(height: size * part)
                        }
                    Rectangle().fill(Color.app(.text)).frame(width: size, height: 2)
                        .offset(y: size / 2 - size * part)
                } else {
                    image.resizable().scaledToFit()
                }
            } else {
                IconView(.layers).role(.heading, .muted)
            }
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: Motion.layer), value: part)
        .accessibilityHidden(true)
        .task(id: picture) {
            guard let picture else { return }
            data = await images.load(picture)
        }
    }
}

/// A spool from the side: the ring is as thick as the filament that is left.
public struct SpoolRing: View {
    let color: String?
    let part: Double?
    let size: Double

    public init(color: String?, part: Double?, size: Double) {
        self.color = color
        self.part = part
        self.size = size
    }

    public var body: some View {
        ZStack {
            Circle().fill(Color.app(.well))
            Circle().fill(Color(filament: color)).padding(size * 0.3 * (1 - (part ?? 1)))
            Circle().fill(Color.app(.base)).padding(size * 0.36)
            Circle().stroke(Color.app(.muted), lineWidth: 1)
            Circle().stroke(Color.app(.muted), lineWidth: 1).padding(size * 0.36)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
