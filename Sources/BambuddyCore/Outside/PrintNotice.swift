import BambuddyAPI
import Foundation

/// What a message about a printer has next to its text. The phone reads it from the server of the person.
public struct PrintNotice: Equatable, Sendable {
    /// The names go into the message and come back after a tap.
    public enum Button: String, Codable, Sendable {
        case pause, resume, stop

        /// nil for a stop: the app opens and asks, because a stopped print cannot continue.
        public var command: PrinterRemote.Command? {
            switch self {
            case .pause: .pause
            case .resume: .resume
            case .stop: nil
            }
        }
    }

    /// iOS gives an extension about 30 seconds for a message.
    public static let patience = 20.0

    /// A picture of the camera as a JPEG.
    public var picture: Data?
    public var buttons: [Button]

    public init(picture: Data? = nil, buttons: [Button] = []) {
        self.picture = picture
        self.buttons = buttons
    }

    public static func buttons(for status: PrinterStatus) -> [Button] {
        [.pause, .resume, .stop].filter { button in
            let command: PrinterCommand = switch button {
            case .pause: .pause
            case .resume: .resume
            case .stop: .stop
            }
            return status.allows(command)
        }
    }

    /// nil when the server does not answer in time. The message then has only its text.
    public static func read(
        printer: Int, _ services: AppServices, patience: Double = patience,
    ) async -> PrintNotice? {
        async let picture = picture(of: printer, services, patience: patience)
        let snapshot = await first(services.clock, patience) {
            try? await PrinterReader.read(services).get().first { $0.id == printer }
        }
        guard let snapshot else { return nil }
        return await PrintNotice(picture: picture, buttons: buttons(for: snapshot.status))
    }

    /// nil for a printer without a camera, and for a camera that is too slow.
    public static func picture(
        of printer: Int, _ services: AppServices, patience: Double = patience,
    ) async -> Data? {
        guard let session = services.store.load(), session.credential != nil else { return nil }
        let client = services.client(for: session)
        return await first(services.clock, patience) {
            let data = try? await client.cameraImage(printer: printer)
            return data?.isEmpty == true ? nil : data
        }
    }

    /// The value, or nil when the time ends first.
    private static func first<Value: Sendable>(
        _ clock: any AppClock, _ seconds: Double, _ read: @escaping @Sendable () async -> Value?,
    ) async -> Value? {
        await withTaskGroup(of: Value?.self) { group in
            group.addTask(operation: read)
            group.addTask {
                try? await clock.sleep(seconds)
                return nil
            }
            let value = await group.next() ?? nil
            group.cancelAll()
            return value
        }
    }
}
