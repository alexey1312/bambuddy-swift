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

    /// The Apple TV listens in the home network while its connection screen is open.
    public struct LocalPairingHost: PairingHost {
        private let address: @Sendable () -> String?

        public init() {
            address = { Self.homeAddress() }
        }

        init(address: String) {
            self.address = { address }
        }

        public func listen(
            check: @escaping @Sendable (SavedSession) async -> PairingAnswer,
        ) -> AsyncStream<PairingEvent> {
            AsyncStream { events in
                guard let host = address(), let listener = try? NWListener(using: .tcp) else {
                    events.finish()
                    return
                }
                let key = Curve25519.KeyAgreement.PrivateKey()
                listener.newConnectionLimit = 20
                listener.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        guard let port = listener.port?.rawValue else { return }
                        events.yield(.offer(PairingOffer(
                            host: host, port: port, key: key.publicKey.rawRepresentation,
                        )))
                    case .failed: events.finish()
                    default: break
                    }
                }
                listener.newConnectionHandler = { connection in
                    Task {
                        if let session = await Self.serve(connection, key, check) {
                            events.yield(.signedIn(session))
                        }
                    }
                }
                events.onTermination = { _ in listener.cancel() }
                listener.start(queue: .global(qos: .userInitiated))
            }
        }

        private static func serve(
            _ connection: NWConnection, _ key: Curve25519.KeyAgreement.PrivateKey,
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
            let answer = await check(session)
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
        public init() {}

        public func send(_ session: SavedSession, to offer: PairingOffer) async -> PairingAnswer {
            guard let port = NWEndpoint.Port(rawValue: offer.port) else { return .noAnswer }
            let connection = NWConnection(host: NWEndpoint.Host(offer.host), port: port, using: .tcp)
            let limit = connection.end(after: 30)
            defer {
                limit.cancel()
                connection.cancel()
            }
            connection.start(queue: .global(qos: .userInitiated))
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
#endif
