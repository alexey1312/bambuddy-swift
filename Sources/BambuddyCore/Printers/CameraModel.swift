import BambuddyAPI
import Foundation
import ReflexKit

/// Image data. The JSON form has only the size, so a tool can read the state.
public struct ImageData: Encodable, Equatable, Sendable {
    public let bytes: Data

    public init(_ bytes: Data) {
        self.bytes = bytes
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode("\(bytes.count) bytes")
    }
}

public enum CameraAction: Sendable {
    /// A view with the camera appeared. `stream` asks for the live stream and not for one image each 2 seconds.
    case show(stream: Bool)
    case hide(stream: Bool)
    case retry
}

public enum CameraMessage: Sendable {
    case setActive(Bool)
    case image(Data, at: Date)
    case failed
    case tick(Date)
}

public struct CameraState: Encodable, Equatable, Sendable {
    public var image: ImageData?
    public var imageDate: Date?
    /// The last attempts failed. The old image stays visible.
    public var hasFailed = false
    /// The age of the image when it is more than 10 seconds.
    public var age: Int?
    public var viewers = 0
    public var streamViewers = 0
    public var isActive = true

    var mode: Mode {
        !isActive || viewers == 0 ? .off : streamViewers > 0 ? .stream : .images
    }

    enum Mode {
        case off, images, stream
    }
}

public final class CameraModel: ScreenModel<CameraState, CameraAction, CameraMessage> {
    static let interval = 2.0
    static let retryDelay = 5.0
    static let oldAge = 10

    private let printer: Int
    private let client: BambuddyClient
    private let clock: any AppClock

    init(printer: Int, client: BambuddyClient, clock: any AppClock) {
        self.printer = printer
        self.client = client
        self.clock = clock
        super.init(initialState: CameraState())
    }

    override public func update(_ state: inout CameraState, _ event: Event) -> Effect<CameraMessage> {
        let old = state.mode
        switch event {
        case let .action(.show(stream)):
            state.viewers += 1
            state.streamViewers += stream ? 1 : 0
        case let .action(.hide(stream)):
            state.viewers = max(state.viewers - 1, 0)
            state.streamViewers = max(state.streamViewers - (stream ? 1 : 0), 0)
        case .action(.retry):
            state.hasFailed = false
            return play(state.mode)
        case let .message(.setActive(isActive)):
            state.isActive = isActive
        case let .message(.image(data, date)):
            state.image = ImageData(data)
            state.imageDate = date
            state.hasFailed = false
            state.age = nil
        case .message(.failed):
            state.hasFailed = true
        case let .message(.tick(now)):
            let age = state.imageDate.map { Int(now.timeIntervalSince($0)) } ?? 0
            state.age = age > Self.oldAge ? age : nil
        }
        return state.mode == old ? .none : play(state.mode)
    }

    private func play(_ mode: CameraState.Mode) -> Effect<CameraMessage> {
        guard mode != .off else {
            return .merge(.cancel("camera"), .cancel("age"))
        }
        return .merge(
            .run(id: "camera") { [printer, client, clock] send in
                if mode == .stream {
                    await Self.stream(printer, client, clock, send)
                }
                // The stream ended or this platform has none.
                while !Task.isCancelled {
                    var delay = Self.interval
                    do {
                        try await send(.image(client.cameraImage(printer: printer), at: clock.now()))
                    } catch {
                        guard !Task.isCancelled else { return }
                        send(.failed)
                        delay = Self.retryDelay
                    }
                    guard await (try? clock.sleep(delay)) != nil else { return }
                }
            },
            .run(id: "age") { [clock] send in
                while await (try? clock.sleep(Self.interval)) != nil {
                    send(.tick(clock.now()))
                }
            },
        )
    }

    private static func stream(
        _ printer: Int, _ client: BambuddyClient, _ clock: any AppClock,
        _ send: @escaping Effect<CameraMessage>.Send,
    ) async {
        do {
            guard let images = try await client.cameraStream(printer: printer) else { return }
            for try await image in images {
                send(.image(image, at: clock.now()))
            }
        } catch {
            // The images continue as single requests.
        }
    }
}

/// The pictures of prints. A view asks for one when it appears.
@MainActor
public final class ImageLibrary {
    public enum Picture: Hashable, Sendable {
        case archive(Int)
        /// The print that runs on a printer. The name makes a new entry for each new print.
        case cover(printer: Int, job: String)
        /// A public image of MakerWorld, through the server.
        case model(String)
        case file(Int)
        case plate(PrintSource, Int)
        /// The name makes a new entry for each new picture.
        case project(Int, name: String)
    }

    private static let limit = 200

    private let client: BambuddyClient
    private var cache: [Picture: Data] = [:]

    public init(client: BambuddyClient) {
        self.client = client
    }

    public func cached(_ picture: Picture) -> Data? {
        cache[picture]
    }

    public func load(_ picture: Picture) async -> Data? {
        if let data = cache[picture] {
            return data
        }
        let data: Data? = switch picture {
        case let .archive(id): try? await client.archiveImage(id)
        case let .model(url): try? await client.modelImage(url)
        case let .file(id): try? await client.fileImage(id)
        case let .plate(source, plate): try? await client.plateImage(of: source, plate: plate)
        case let .project(id, _): try? await client.projectImage(id)
        case let .cover(printer, _): try? await client.coverImage(printer: printer)
        }
        if cache.count >= Self.limit {
            cache.removeAll()
        }
        cache[picture] = data
        return data
    }
}
