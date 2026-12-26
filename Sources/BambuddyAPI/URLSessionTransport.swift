import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public struct URLSessionTransport: BambuddyTransport {
    private let session: URLSession
    let slow: URLSession
    private let streams: URLSession

    public init() {
        self.init { _ in }
    }

    /// The host can add its own values, for example a proxy.
    public init(configure: (URLSessionConfiguration) -> Void) {
        let configuration = URLSessionConfiguration.ephemeral
        configure(configuration)
        configuration.timeoutIntervalForRequest = 15
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        // The credential goes in a header. The app keeps no cookie.
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        session = URLSession(configuration: configuration)
        configuration.timeoutIntervalForRequest = 90
        streams = URLSession(configuration: configuration)
        configuration.timeoutIntervalForRequest = 180
        slow = URLSession(configuration: configuration)
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let (data, response) = try await (request.isSlow ? slow : session).data(for: URLRequest(request))
        guard let http = response as? HTTPURLResponse else { throw APIError.badAnswer }
        return HTTPResponse(
            status: http.statusCode, cookie: http.value(forHTTPHeaderField: "Set-Cookie"), body: data,
        )
    }

    public func download(_ request: HTTPRequest, to file: URL) async throws -> HTTPResponse {
        let (source, response) = try await slow.download(for: URLRequest(request))
        defer { try? FileManager.default.removeItem(at: source) }
        guard let http = response as? HTTPURLResponse else { throw APIError.badAnswer }
        guard http.statusCode == 200 else {
            return try HTTPResponse(status: http.statusCode, body: Data(contentsOf: source))
        }
        try FileManager.default.moveItem(at: source, to: file)
        return HTTPResponse(status: http.statusCode)
    }

    public func webSocket(_ url: URL) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { continuation in
            let socket = streams.webSocketTask(with: url)
            socket.resume()
            let reader = Task {
                do {
                    while !Task.isCancelled {
                        switch try await socket.receive() {
                        case let .string(text): continuation.yield(text)
                        case let .data(data): continuation.yield(String(decoding: data, as: UTF8.self))
                        @unknown default: break
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            let pinger = Task {
                while !Task.isCancelled {
                    try await Task.sleep(for: .seconds(25))
                    try await socket.send(.string(#"{"type":"ping"}"#))
                }
            }
            continuation.onTermination = { _ in
                reader.cancel()
                pinger.cancel()
                socket.cancel(with: .goingAway, reason: nil)
            }
        }
    }

    public func imageStream(_ request: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
        #if canImport(FoundationNetworking)
            nil
        #else
            AsyncThrowingStream { continuation in
                let task = Task {
                    do {
                        let (bytes, response) = try await streams.bytes(for: URLRequest(request))
                        guard let http = response as? HTTPURLResponse else { throw APIError.badAnswer }
                        guard http.statusCode == 200 else {
                            throw http.statusCode == 401 ? APIError.unauthorized : APIError.rejected(
                                status: http.statusCode, message: nil,
                            )
                        }
                        var parser = MJPEGParser()
                        for try await byte in bytes {
                            if let image = parser.append(byte) {
                                continuation.yield(image)
                            }
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        #endif
    }
}

extension URLRequest {
    init(_ request: HTTPRequest) {
        self.init(url: request.url)
        httpMethod = request.method
        httpBody = request.body
        for (name, value) in request.headers {
            setValue(value, forHTTPHeaderField: name)
        }
    }
}
