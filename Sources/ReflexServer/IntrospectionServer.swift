#if DEBUG
    import Foundation
    #if canImport(Darwin)
        import Darwin
    #elseif canImport(Glibc)
        import Glibc
    #endif

    /// Where the server listens. The two forms stay on this machine.
    public enum IntrospectionEndpoint: Equatable, Sendable {
        case unix(path: String)
        case tcp(port: UInt16)
    }

    public enum IntrospectionTransportError: Error, Equatable, Sendable {
        case posix(call: String, code: Int32)
        case pathTooLong
        case lineTooLong
    }

    /// One connection carries one request line and one answer line. A Release build does not contain this file.
    public final class IntrospectionServer: Sendable {
        private let endpoint: IntrospectionEndpoint
        private let handler: @Sendable (Data) async -> Data

        public init(endpoint: IntrospectionEndpoint, handler: @escaping @Sendable (Data) async -> Data) {
            self.endpoint = endpoint
            self.handler = handler
        }

        /// Accepts connections on its own thread until the process ends.
        public func start() throws {
            signal(SIGPIPE, SIG_IGN)
            if case let .unix(path) = endpoint {
                unlink(path)
            }
            let listener = try Socket.open(endpoint)
            var reuse: Int32 = 1
            setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
            guard try Socket.withAddress(endpoint, { bind(listener, $0, $1) }) == 0, listen(listener, 8) == 0 else {
                let code = errno
                close(listener)
                throw IntrospectionTransportError.posix(call: "bind", code: code)
            }
            let thread = Thread { [handler] in
                while true {
                    let connection = accept(listener, nil, nil)
                    guard connection >= 0 else {
                        if errno == EINTR { continue }
                        return
                    }
                    Self.serve(connection, handler)
                }
            }
            thread.name = "reflex.introspection"
            thread.start()
        }

        private static func serve(_ connection: Int32, _ handler: @escaping @Sendable (Data) async -> Data) {
            defer { close(connection) }
            guard let line = try? Socket.readLine(connection), !line.isEmpty else { return }
            let answer = Answer()
            let done = DispatchSemaphore(value: 0)
            Task {
                answer.data = await handler(line)
                done.signal()
            }
            done.wait()
            Socket.writeLine(answer.data, connection)
        }

        /// The semaphore orders the write in the task and the read on the thread.
        private final class Answer: @unchecked Sendable {
            var data = Data()
        }
    }

    public enum IntrospectionClient {
        public static func send(_ line: Data, to endpoint: IntrospectionEndpoint) throws -> Data {
            let connection = try Socket.open(endpoint)
            defer { close(connection) }
            guard try Socket.withAddress(endpoint, { connect(connection, $0, $1) }) == 0 else {
                throw IntrospectionTransportError.posix(call: "connect", code: errno)
            }
            Socket.writeLine(line, connection)
            return try Socket.readLine(connection)
        }
    }

    enum Socket {
        static func open(_ endpoint: IntrospectionEndpoint) throws -> Int32 {
            #if canImport(Glibc)
                let stream = Int32(SOCK_STREAM.rawValue)
            #else
                let stream = SOCK_STREAM
            #endif
            let family = if case .unix = endpoint { AF_UNIX } else { AF_INET }
            let descriptor = socket(family, stream, 0)
            guard descriptor >= 0 else { throw IntrospectionTransportError.posix(call: "socket", code: errno) }
            return descriptor
        }

        static func withAddress<Result>(
            _ endpoint: IntrospectionEndpoint,
            _ body: (UnsafePointer<sockaddr>, socklen_t) -> Result,
        ) throws -> Result {
            switch endpoint {
            case let .unix(path):
                var address = sockaddr_un()
                address.sun_family = sa_family_t(AF_UNIX)
                let bytes = Array(path.utf8)
                guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else {
                    throw IntrospectionTransportError.pathTooLong
                }
                withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
                return withUnsafePointer(to: &address) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        body($0, socklen_t(MemoryLayout<sockaddr_un>.size))
                    }
                }
            case let .tcp(port):
                var address = sockaddr_in()
                address.sin_family = sa_family_t(AF_INET)
                address.sin_port = port.bigEndian
                address.sin_addr.s_addr = inet_addr("127.0.0.1")
                return withUnsafePointer(to: &address) {
                    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                        body($0, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
            }
        }

        static func readLine(_ descriptor: Int32) throws -> Data {
            var line = Data()
            var chunk = [UInt8](repeating: 0, count: 65536)
            while true {
                let count = read(descriptor, &chunk, chunk.count)
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return line }
                if let end = chunk[..<count].firstIndex(of: 0x0A) {
                    line.append(contentsOf: chunk[..<end])
                    return line
                }
                line.append(contentsOf: chunk[..<count])
                guard line.count < 1 << 22 else { throw IntrospectionTransportError.lineTooLong }
            }
        }

        static func writeLine(_ line: Data, _ descriptor: Int32) {
            let bytes = [UInt8](line) + [0x0A]
            var offset = 0
            while offset < bytes.count {
                let count = bytes[offset...].withUnsafeBytes { write(descriptor, $0.baseAddress, $0.count) }
                if count < 0, errno == EINTR { continue }
                guard count > 0 else { return }
                offset += count
            }
        }
    }
#endif
