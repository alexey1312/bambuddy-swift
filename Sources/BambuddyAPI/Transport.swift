import Foundation

public struct HTTPRequest: Equatable, Sendable {
    public var method: String
    public var url: URL
    public var headers: [String: String]
    public var body: Data?
    /// The server needs minutes for the answer, for example when it downloads a file.
    public var isSlow = false

    public init(method: String = "GET", url: URL, headers: [String: String] = [:], body: Data? = nil) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
    }
}

public struct HTTPResponse: Equatable, Sendable {
    public var status: Int
    /// The value of the `Set-Cookie` header.
    public var cookie: String?
    public var body: Data

    public init(status: Int, cookie: String? = nil, body: Data = Data()) {
        self.status = status
        self.cookie = cookie
        self.body = body
    }
}

/// The boundary to the network. The apps use URLSession; the demo and the tests use a simulated server.
public protocol BambuddyTransport: Sendable {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse

    /// Sends a body from the disk. `progress` gets values from 0 to 1.
    func upload(
        _ request: HTTPRequest, from file: URL, progress: @escaping @Sendable (Double) -> Void,
    ) async throws -> HTTPResponse

    /// Writes the body of a good answer to the disk. The body of the result is then empty.
    /// `progress` gets the received bytes and the size of the body, or nil when the server does not name it.
    func download(
        _ request: HTTPRequest, to file: URL, progress: @escaping @Sendable (Int, Int?) -> Void,
    ) async throws -> HTTPResponse

    /// The text messages of a WebSocket. The stream ends with an error when the connection ends.
    func webSocket(_ url: URL) -> AsyncThrowingStream<String, any Error>

    /// The images of an MJPEG stream; nil when this platform has no stream.
    func imageStream(_ request: HTTPRequest) -> AsyncThrowingStream<Data, any Error>?
}

public enum APIError: Error, Equatable, Sendable {
    /// No answer: no network, an incorrect address, a timeout.
    case unreachable
    /// The server does not accept the credential.
    case unauthorized
    /// The server has no valid sign-in to Bambu Cloud. The session with the server is valid.
    case cloudSignIn
    /// The account has no permission for this command.
    case forbidden
    /// The server refused the request and gave a reason.
    case rejected(status: Int, message: String?)
    /// The answer is not from a Bambuddy server.
    case badAnswer
    case cancelled

    public init(_ error: any Error) {
        self = switch error {
        case let error as APIError: error
        case is CancellationError: .cancelled
        case let error as URLError where error.code == .cancelled: .cancelled
        case is DecodingError: .badAnswer
        default: .unreachable
        }
    }
}
