import BambuddyAPI
import BambuddyDemo
import Foundation

/// The time. A test replaces it, so no test waits.
public protocol AppClock: Sendable {
    func now() -> Date
    func sleep(_ seconds: Double) async throws
}

public struct SystemClock: AppClock {
    public init() {}

    public func now() -> Date {
        Date()
    }

    public func sleep(_ seconds: Double) async throws {
        try await Task.sleep(for: .seconds(seconds))
    }
}

/// What the app keeps between two starts.
public struct SavedSession: Codable, Equatable, Sendable {
    public var address: ServerAddress
    /// nil after a sign-out: the address stays for the next sign-in.
    public var credential: Credential?
    public var isDemo: Bool
    /// The name that the user gave to the server.
    public var name: String?
    /// A phone gave its session to this device. Only the phone can end it on the server.
    public var isShared: Bool?

    public init(
        address: ServerAddress, credential: Credential?, isDemo: Bool = false, name: String? = nil,
        isShared: Bool? = nil,
    ) {
        self.address = address
        self.credential = credential
        self.isDemo = isDemo
        self.name = name
        self.isShared = isShared
    }

    /// The name of the user, or a short form of the address.
    public var title: String {
        heading ?? address.shortName
    }

    /// The title of a screen. nil when the server has only a number for an address.
    public var heading: String? {
        name ?? (address.isName ? address.shortName : nil)
    }

    /// A text without letters is no name.
    static func name(from text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : String(text.prefix(40))
    }

    /// The two sessions are different only in their names.
    func isSameConnection(as other: SavedSession) -> Bool {
        address == other.address && credential == other.credential && isDemo == other.isDemo
    }
}

/// The protected storage of the platform.
public protocol SessionStore: Sendable {
    func load() -> SavedSession?
    func save(_ session: SavedSession?)
    /// The account next to an API key. It is not a part of the session, so a watch and an Apple TV never get it.
    func loadAccount() -> SavedAccount?
    func saveAccount(_ account: SavedAccount?)
    /// All servers of this device, with the open one.
    func loadServers() -> [SavedServer]
    func saveServers(_ servers: [SavedServer])
}

/// Storage for the CLI, the tests and the previews.
public final class MemorySessionStore: SessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var session: SavedSession?
    private var account: SavedAccount?
    private var servers: [SavedServer] = []

    public init(_ session: SavedSession? = nil) {
        self.session = session
    }

    public func load() -> SavedSession? {
        lock.withLock { session }
    }

    public func save(_ session: SavedSession?) {
        lock.withLock { self.session = session }
    }

    public func loadAccount() -> SavedAccount? {
        lock.withLock { account }
    }

    public func saveAccount(_ account: SavedAccount?) {
        lock.withLock { self.account = account }
    }

    public func loadServers() -> [SavedServer] {
        lock.withLock { servers }
    }

    public func saveServers(_ servers: [SavedServer]) {
        lock.withLock { self.servers = servers }
    }
}

/// The language of the interface.
public enum Language: String, Codable, Sendable, CaseIterable, Identifiable {
    case system, english = "en", russian = "ru", kazakh = "kk"

    public var id: String {
        rawValue
    }
}

/// Keeps the choices that do not belong to a server. They stay after a sign-out.
public protocol PreferenceStore: Sendable {
    func loadLanguage() -> Language
    func saveLanguage(_ language: Language)
    /// The user wants a message at the end of a print.
    func loadMessages() -> Bool
    func saveMessages(_ isOn: Bool)
    /// The connection to the push service. It has secrets, so it stays in protected storage.
    func loadPush() -> PushRegistration?
    func savePush(_ registration: PushRegistration?)
    /// The person saw the tour, or skipped it.
    func loadTour() -> Bool
    func saveTour()
    func loadRating() -> RatingMemory
    func saveRating(_ memory: RatingMemory)
    /// nil when a message always has its sound.
    func loadQuiet() -> QuietHours?
    func saveQuiet(_ quiet: QuietHours?)
    /// The last state of each printer, for the next check without the app.
    func loadPrinterMemory() -> PrinterMemory
    func savePrinterMemory(_ memory: PrinterMemory)
    /// The Mac shows the app in the menu bar.
    func loadMenuBar() -> Bool
    func saveMenuBar(_ isOn: Bool)
}

/// A platform without messages, a tour or a rating keeps no choice.
public extension PreferenceStore {
    func loadTour() -> Bool {
        true
    }

    func saveTour() {}

    func loadRating() -> RatingMemory {
        RatingMemory()
    }

    func saveRating(_: RatingMemory) {}

    func loadQuiet() -> QuietHours? {
        nil
    }

    func saveQuiet(_: QuietHours?) {}

    func loadPrinterMemory() -> PrinterMemory {
        PrinterMemory()
    }

    func savePrinterMemory(_: PrinterMemory) {}

    func loadMessages() -> Bool {
        false
    }

    func saveMessages(_: Bool) {}

    func loadPush() -> PushRegistration? {
        nil
    }

    func savePush(_: PushRegistration?) {}

    func loadMenuBar() -> Bool {
        false
    }

    func saveMenuBar(_: Bool) {}
}

public final class MemoryPreferenceStore: PreferenceStore, @unchecked Sendable {
    private let lock = NSLock()
    private var language: Language
    private var hasMessages = false
    private var push: PushRegistration?
    private var hasSeenTour: Bool
    private var rating = RatingMemory()
    private var quiet: QuietHours?
    private var printers = PrinterMemory()
    private var hasMenuBar = false

    public func loadMenuBar() -> Bool {
        lock.withLock { hasMenuBar }
    }

    public func saveMenuBar(_ isOn: Bool) {
        lock.withLock { hasMenuBar = isOn }
    }

    public func loadPrinterMemory() -> PrinterMemory {
        lock.withLock { printers }
    }

    public func savePrinterMemory(_ memory: PrinterMemory) {
        lock.withLock { printers = memory }
    }

    public func loadQuiet() -> QuietHours? {
        lock.withLock { quiet }
    }

    public func saveQuiet(_ quiet: QuietHours?) {
        lock.withLock { self.quiet = quiet }
    }

    public init(_ language: Language = .system, hasSeenTour: Bool = true) {
        self.language = language
        self.hasSeenTour = hasSeenTour
    }

    public func loadTour() -> Bool {
        lock.withLock { hasSeenTour }
    }

    public func saveTour() {
        lock.withLock { hasSeenTour = true }
    }

    public func loadRating() -> RatingMemory {
        lock.withLock { rating }
    }

    public func saveRating(_ memory: RatingMemory) {
        lock.withLock { rating = memory }
    }

    public func loadLanguage() -> Language {
        lock.withLock { language }
    }

    public func saveLanguage(_ language: Language) {
        lock.withLock { self.language = language }
    }

    public func loadMessages() -> Bool {
        lock.withLock { hasMessages }
    }

    public func saveMessages(_ isOn: Bool) {
        lock.withLock { hasMessages = isOn }
    }

    public func loadPush() -> PushRegistration? {
        lock.withLock { push }
    }

    public func savePush(_ registration: PushRegistration?) {
        lock.withLock { push = registration }
    }
}

/// Opens an address outside the app: in the browser or in a different app.
public typealias OpenURL = @MainActor @Sendable (URL) -> Void

/// All that the core needs from its host.
public struct AppServices: Sendable {
    public var transport: any BambuddyTransport
    public var store: any SessionStore
    public var preferences: any PreferenceStore
    public var clock: any AppClock
    /// nil when the platform shows no messages.
    public var notifier: (any PrintNotifier)?
    /// The Lock Screen shows the progress of a print.
    public var hasActivities = true
    /// nil when the platform has no messages without a delay.
    public var push: PushService?
    /// nil when the platform has no Tailscale inside the app.
    public var tailnet: (any TailnetAccess)?
    /// An Apple TV accepts the sign-in of a phone. nil on each other device.
    public var pairingHost: (any PairingHost)?
    /// nil when the platform cannot give its sign-in to an Apple TV.
    public var pairingSender: (any PairingSender)?
    /// The platform has a window for a rating.
    public var hasRating = false
    /// The platform is a Mac.
    public var hasMenuBar = false
    /// nil when the platform has one icon only.
    public var icons: (any IconSwitch)?
    /// nil when the platform cannot ask for Face ID, Touch ID or its code.
    public var lock: (any DeviceLock)?
    /// nil when the platform has no language model.
    public var searchReader: (any SearchReader)?
    /// Makes the simulated server for the demo.
    public var makeDemo: @Sendable () -> any BambuddyTransport
    public var open: OpenURL

    public init(
        transport: any BambuddyTransport = URLSessionTransport(),
        store: any SessionStore,
        preferences: any PreferenceStore = MemoryPreferenceStore(),
        clock: any AppClock = SystemClock(),
        notifier: (any PrintNotifier)? = nil,
        push: PushService? = nil,
        makeDemo: (@Sendable () -> any BambuddyTransport)? = nil,
        open: @escaping OpenURL = { _ in },
    ) {
        self.open = open
        self.transport = transport
        self.store = store
        self.preferences = preferences
        self.clock = clock
        self.notifier = notifier
        self.push = push
        self.makeDemo = makeDemo ?? {
            DemoServer(
                now: { clock.now() }, sleep: { try await clock.sleep($0) }, network: DemoNetwork(checkSeconds: 2),
            )
        }
    }

    public func client(for session: SavedSession, onSessionEnd: (@Sendable () -> Void)? = nil) -> BambuddyClient {
        BambuddyClient(
            address: session.address,
            credential: session.credential ?? .none,
            transport: session.isDemo ? makeDemo() : transport,
            onSessionEnd: onSessionEnd,
        )
    }
}

/// An error in the form that a screen shows. The interface has the text for each kind.
public struct UserError: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case unreachable, unauthorized, forbidden, rejected, badAnswer
        /// The address is not correct.
        case address
        /// The server accepted a command, but the printer did not do it in time.
        case notConfirmed
        /// The printer went back to its old value.
        case checkRefused
        /// The temperature is above the limit.
        case limit
        /// The text has no link of a model.
        case notAModel
        case chineseSite
        case noModel
        /// A paid, private or region-locked model, or an account without the permission.
        case modelRefused
        /// MakerWorld does not answer the server: a CAPTCHA, a limit or no connection.
        case makerWorld
        case cloudSignIn, cloudRefused, captcha
        case slicing
        /// The server does not know the job of a slice any more.
        case lostSlice
        /// The file has no G-code with layers.
        case noLayers
    }

    public var kind: Kind
    /// The reason in the words of the server.
    public var reason: String?

    public init(_ kind: Kind, reason: String? = nil) {
        self.kind = kind
        self.reason = reason
    }

    init(_ error: APIError) {
        // The type is explicit: `.unauthorized` alone is also an `APIError`, and this initializer would call itself.
        switch error {
        case .unreachable, .cancelled: self.init(Kind.unreachable)
        case .unauthorized: self.init(Kind.unauthorized)
        case .cloudSignIn: self.init(Kind.cloudSignIn)
        case .forbidden: self.init(Kind.forbidden)
        case let .rejected(_, message): self.init(Kind.rejected, reason: message)
        case .badAnswer: self.init(Kind.badAnswer)
        }
    }
}

/// Runs a request and gives a result with a typed error.
func attempt<Value: Sendable>(_ work: @Sendable () async throws -> Value) async -> Result<Value, APIError> {
    do {
        return try await .success(work())
    } catch {
        return .failure(APIError(error))
    }
}
