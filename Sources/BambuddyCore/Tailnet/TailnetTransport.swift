import BambuddyAPI
import Foundation

/// Sends the requests for an address of Tailscale through the device in the app. Other requests go directly.
public struct TailnetTransport: BambuddyTransport {
    private let node: TailnetNode
    private let direct: any BambuddyTransport

    public init(_ node: TailnetNode, direct: any BambuddyTransport = URLSessionTransport()) {
        self.node = node
        self.direct = direct
    }

    private func usesNode(_ url: URL) -> Bool {
        node.network?.contains(url.host() ?? "") == true
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        guard usesNode(request.url) else { return try await direct.send(request) }
        return try await node.transport().send(request)
    }

    public func upload(
        _ request: HTTPRequest, from file: URL, progress: @escaping @Sendable (Double) -> Void,
    ) async throws -> HTTPResponse {
        guard usesNode(request.url) else {
            return try await direct.upload(request, from: file, progress: progress)
        }
        return try await node.transport().upload(request, from: file, progress: progress)
    }

    public func download(
        _ request: HTTPRequest, to file: URL, progress: @escaping @Sendable (Int, Int?) -> Void,
    ) async throws -> HTTPResponse {
        guard usesNode(request.url) else {
            return try await direct.download(request, to: file, progress: progress)
        }
        return try await node.transport().download(request, to: file, progress: progress)
    }

    public func webSocket(_ url: URL) -> AsyncThrowingStream<String, any Error> {
        usesNode(url) ? through { $0.webSocket(url) } : direct.webSocket(url)
    }

    public func imageStream(_ request: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
        usesNode(request.url) ? through { $0.imageStream(request) } : direct.imageStream(request)
    }

    private func through<Item: Sendable>(
        _ open: @escaping @Sendable (any BambuddyTransport) -> AsyncThrowingStream<Item, any Error>?,
    ) -> AsyncThrowingStream<Item, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task { [node] in
                do {
                    if let items = try await open(node.transport()) {
                        for try await item in items {
                            continuation.yield(item)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
