#if os(iOS) || os(macOS) || os(tvOS)
    import CryptoKit
    import Foundation
    import Network

    /// The encryption between the two devices. The key of the Apple TV comes from its QR code.
    struct PairingBox {
        private let toHost, toPhone: SymmetricKey

        init(own: Curve25519.KeyAgreement.PrivateKey, other: Data, host: Data, phone: Data) throws {
            let secret = try own.sharedSecretFromKeyAgreement(with: .init(rawRepresentation: other))
            func key(_ use: String) -> SymmetricKey {
                secret.hkdfDerivedSymmetricKey(
                    using: SHA256.self, salt: Data("layerbay-tv-1".utf8), sharedInfo: Data(use.utf8) + host + phone,
                    outputByteCount: 32,
                )
            }
            toHost = key("session")
            toPhone = key("answer")
        }

        func seal(_ session: SavedSession) throws -> Data {
            try ChaChaPoly.seal(JSONEncoder().encode(session), using: toHost).combined
        }

        func session(in data: Data) throws -> SavedSession {
            try JSONDecoder().decode(
                SavedSession.self, from: ChaChaPoly.open(.init(combined: data), using: toHost),
            )
        }

        func seal(_ answer: PairingAnswer) throws -> Data {
            try ChaChaPoly.seal(Data(answer.rawValue.utf8), using: toPhone).combined
        }

        func answer(in data: Data) throws -> PairingAnswer? {
            try PairingAnswer(
                rawValue: String(decoding: ChaChaPoly.open(.init(combined: data), using: toPhone), as: UTF8.self),
            )
        }
    }

    private struct BrokenExchange: Error {}

    /// One message: four bytes with its length, then the data.
    private extension NWConnection {
        static let limit = 16384

        func put(_ data: Data) async throws {
            let length = UInt32(data.count)
            let head = Data([24, 16, 8, 0].map { UInt8(truncatingIfNeeded: length >> $0) })
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
                send(content: head + data, completion: .contentProcessed { error in
                    if let error { done.resume(throwing: error) } else { done.resume() }
                })
            }
        }

        func take() async throws -> Data {
            let length = try await read(4).reduce(0) { $0 << 8 | Int($1) }
            guard (1 ... Self.limit).contains(length) else { throw BrokenExchange() }
            return try await read(length)
        }

        private func read(_ count: Int) async throws -> Data {
            try await withCheckedThrowingContinuation { done in
                receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
                    if let data, data.count == count {
                        done.resume(returning: data)
                    } else {
                        done.resume(throwing: error ?? BrokenExchange())
                    }
                }
            }
        }

        /// A connection without an answer ends after this time.
        func end(after seconds: Double) -> Task<Void, Never> {
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                if !Task.isCancelled { cancel() }
            }
        }
    }

    /// The key and the port of the code. They stay the same until a phone signs in.
    private final class PairingIdentity: @unchecked Sendable {
        private let lock = NSLock()
        private var current = Curve25519.KeyAgreement.PrivateKey()
        private var lastPort: UInt16?

        var key: Curve25519.KeyAgreement.PrivateKey {
            lock.withLock { current }
        }

        var port: UInt16? {
            get { lock.withLock { lastPort } }
            set { lock.withLock { lastPort = newValue } }
        }

        func renew() {
            lock.withLock { current = Curve25519.KeyAgreement.PrivateKey() }
        }
    }

    /// Is false after the end of the stream. A phone must not get "accepted" after that.
    private final class PairingGate: @unchecked Sendable {
        private let lock = NSLock()
        private var isClosed = false

        var isOpen: Bool {
            lock.withLock { !isClosed }
        }

        func close() {
            lock.withLock { isClosed = true }
        }
    }

    /// The Apple TV listens in the home network while its connection screen is open.
    public struct LocalPairingHost: PairingHost {
        private let address: @Sendable () -> String?
        /// The time in seconds between two looks at the network.
        private let pause: Double
        private let identity = PairingIdentity()

        public init() {
            self.init(pause: 2) { Self.homeAddress() }
        }

        init(address: String) {
            self.init(pause: 2) { address }
        }

        init(pause: Double, address: @escaping @Sendable () -> String?) {
            self.pause = pause
            self.address = address
        }

        public func listen(
            check: @escaping @Sendable (SavedSession) async -> PairingAnswer,
        ) -> AsyncStream<PairingEvent> {
            AsyncStream { events in
                let gate = PairingGate()
                let work = Task { await run(events, gate, check) }
                events.onTermination = { _ in
                    gate.close()
                    work.cancel()
                }
            }
        }

        /// Follows the network: it can come after the start of the app, and the address can change.
        private func run(
            _ events: AsyncStream<PairingEvent>.Continuation, _ gate: PairingGate,
            _ check: @escaping @Sendable (SavedSession) async -> PairingAnswer,
        ) async {
            var listener: NWListener?
            var last: PairingEvent?
            while !Task.isCancelled {
                if let current = listener, current.state != .ready {
                    current.cancel()
                    listener = nil
                }
                var event = PairingEvent.noNetwork
                if let host = address() {
                    if listener == nil {
                        listener = await open(events, gate, check)
                    }
                    if let port = listener?.port?.rawValue {
                        event = .offer(PairingOffer(
                            host: host,
                            port: port,
                            key: identity.key.publicKey.rawRepresentation,
                        ))
                    }
                }
                if event != last {
                    last = event
                    events.yield(event)
                }
                try? await Task.sleep(for: .seconds(pause))
            }
            listener?.cancel()
        }

        /// The last port first, because a phone can already have the code. Then each free port.
        private func open(
            _ events: AsyncStream<PairingEvent>.Continuation, _ gate: PairingGate,
            _ check: @escaping @Sendable (SavedSession) async -> PairingAnswer,
        ) async -> NWListener? {
            for port in [identity.port.flatMap(NWEndpoint.Port.init(rawValue:)), .any].compactMap(\.self) {
                let parameters = NWParameters.tcp
                parameters.allowLocalEndpointReuse = true
                guard let listener = try? NWListener(using: parameters, on: port) else { continue }
                listener.newConnectionLimit = 20
                listener.newConnectionHandler = { [identity] connection in
                    Task {
                        guard let session = await Self.serve(connection, identity.key, events, gate, check)
                        else { return }
                        identity.renew()
                        events.yield(.signedIn(session))
                    }
                }
                let (states, line) = AsyncStream.makeStream(of: NWListener.State.self)
                listener.stateUpdateHandler = { line.yield($0) }
                listener.start(queue: .global(qos: .userInitiated))
                for await state in states {
                    switch state {
                    case .ready:
                        identity.port = listener.port?.rawValue
                        return listener
                    case .setup: continue
                    default: break
                    }
                    break
                }
                listener.cancel()
            }
            return nil
        }

        private static func serve(
            _ connection: NWConnection, _ key: Curve25519.KeyAgreement.PrivateKey,
            _ events: AsyncStream<PairingEvent>.Continuation, _ gate: PairingGate,
            _ check: @Sendable (SavedSession) async -> PairingAnswer,
        ) async -> SavedSession? {
            connection.start(queue: .global(qos: .userInitiated))
            let limit = connection.end(after: 40)
            defer {
                limit.cancel()
                connection.cancel()
            }
            guard let phone = try? await connection.take(), phone.count == 32,
                  let box = try? PairingBox(
                      own: key, other: phone, host: key.publicKey.rawRepresentation, phone: phone,
                  ),
                  let data = try? await connection.take(), let session = try? box.session(in: data)
            else { return nil }
            events.yield(.checking)
            let answer = await check(session)
            guard gate.isOpen else { return nil }
            if answer != .accepted {
                events.yield(.failed(answer))
            }
            if let reply = try? box.seal(answer) {
                try? await connection.put(reply)
            }
            return answer == .accepted ? session : nil
        }

        /// The number of this device in the home network.
        static func homeAddress() -> String? {
            var first: UnsafeMutablePointer<ifaddrs>?
            guard getifaddrs(&first) == 0 else { return nil }
            defer { freeifaddrs(first) }
            var found: [(name: String, address: String)] = []
            for item in sequence(first: first, next: { $0?.pointee.ifa_next }) {
                guard let entry = item?.pointee, let address = entry.ifa_addr,
                      address.pointee.sa_family == UInt8(AF_INET), entry.ifa_flags & UInt32(IFF_UP) != 0
                else { continue }
                let name = String(cString: entry.ifa_name)
                guard name.hasPrefix("en") else { continue }
                var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                guard getnameinfo(
                    address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST,
                ) == 0 else { continue }
                found.append((name, String(decoding: text.prefix { $0 != 0 }.map(UInt8.init), as: UTF8.self)))
            }
            // The cable is en0 on an Apple TV. A number 169.254 means that there is no network.
            return found.sorted { $0.name < $1.name }.first { !$0.address.hasPrefix("169.254.") }?.address
        }
    }

    public struct LocalPairingSender: PairingSender {
        /// The Apple TV needs up to 24 seconds for its tries.
        static let answerLimit = 35.0

        public init() {}

        public func send(_ session: SavedSession, to offer: PairingOffer) async -> PairingAnswer {
            guard let port = NWEndpoint.Port(rawValue: offer.port) else { return .noAnswer }
            let connection = NWConnection(host: NWEndpoint.Host(offer.host), port: port, using: .tcp)
            defer { connection.cancel() }
            if let problem = await connection.open() {
                return problem
            }
            let limit = connection.end(after: Self.answerLimit)
            defer { limit.cancel() }
            do {
                let key = Curve25519.KeyAgreement.PrivateKey()
                let own = key.publicKey.rawRepresentation
                let box = try PairingBox(own: key, other: offer.key, host: offer.key, phone: own)
                try await connection.put(own)
                try await connection.put(box.seal(session))
                return try await box.answer(in: connection.take()) ?? .noAnswer
            } catch {
                return .noAnswer
            }
        }
    }

    private extension NWConnection {
        static let openLimit = 12.0
        /// The person reads the question of the system about the local network.
        static let questionLimit = 60.0

        var isDenied: Bool {
            currentPath?.unsatisfiedReason == .localNetworkDenied
        }

        /// Waits for the connection. nil when it is ready.
        ///
        /// The system refuses the first connection while it asks for the permission, and connects again after a "yes".
        func open() async -> PairingAnswer? {
            let (states, line) = AsyncStream.makeStream(of: NWConnection.State.self)
            stateUpdateHandler = { line.yield($0) }
            start(queue: .global(qos: .userInitiated))
            let limit = Task {
                try? await Task.sleep(for: .seconds(Self.openLimit))
                if isDenied {
                    try? await Task.sleep(for: .seconds(Self.questionLimit))
                }
                if !Task.isCancelled { cancel() }
            }
            defer { limit.cancel() }
            var wasDenied = false
            for await state in states {
                switch state {
                case .ready: return nil
                case .waiting(.posix(.ECONNREFUSED)): return .noAnswer
                case .waiting: wasDenied = isDenied
                case .failed, .cancelled: return wasDenied ? .notAllowed : .noAnswer
                default: break
                }
            }
            return .noAnswer
        }
    }
#endif
