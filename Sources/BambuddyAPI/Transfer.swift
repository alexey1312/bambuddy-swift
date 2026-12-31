import Foundation
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Large bodies go between the disk and the network. They never are in the memory as a whole.
public extension URLSessionTransport {
    func upload(
        _ request: HTTPRequest, from file: URL, progress: @escaping @Sendable (Double) -> Void,
    ) async throws -> HTTPResponse {
        let work = TransferWork()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = slow.uploadTask(with: URLRequest(request), fromFile: file) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let http = response as? HTTPURLResponse {
                        continuation.resume(returning: HTTPResponse(status: http.statusCode, body: data ?? Data()))
                    } else {
                        continuation.resume(throwing: APIError.badAnswer)
                    }
                }
                work.start(task) { task in
                    let total = task.countOfBytesExpectedToSend
                    if total > 0 {
                        progress(min(1, Double(task.countOfBytesSent) / Double(total)))
                    }
                }
            }
        } onCancel: {
            work.cancel()
        }
    }

    func download(
        _ request: HTTPRequest, to file: URL, progress: @escaping @Sendable (Int, Int?) -> Void,
    ) async throws -> HTTPResponse {
        let work = TransferWork()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = slow.downloadTask(with: URLRequest(request)) { source, response, error in
                    // The system removes its file at the end of this function.
                    continuation.resume(with: Result {
                        if let error { throw error }
                        guard let source, let http = response as? HTTPURLResponse else { throw APIError.badAnswer }
                        guard http.statusCode == 200 else {
                            return try HTTPResponse(status: http.statusCode, body: Data(contentsOf: source))
                        }
                        try FileManager.default.moveItem(at: source, to: file)
                        return HTTPResponse(status: http.statusCode)
                    })
                }
                work.start(task) { task in
                    let total = Int(task.countOfBytesExpectedToReceive)
                    if task.countOfBytesReceived > 0 {
                        progress(Int(task.countOfBytesReceived), total > 0 ? total : nil)
                    }
                }
            }
        } onCancel: {
            work.cancel()
        }
    }
}

/// A task that a different thread can cancel, also before its start. It reads the progress some times in a second:
/// this works in the same way in both versions of Foundation.
private final class TransferWork: @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionTask?
    private var isCancelled = false

    func start(_ task: URLSessionTask, _ report: @escaping @Sendable (URLSessionTask) -> Void) {
        let stops = lock.withLock {
            self.task = task
            return isCancelled
        }
        task.resume()
        if stops {
            task.cancel()
        }
        Task { [weak self] in
            while let task = self?.running {
                report(task)
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    func cancel() {
        lock.withLock {
            isCancelled = true
            return task
        }?.cancel()
    }

    private var running: URLSessionTask? {
        lock.withLock { task.flatMap { $0.state == .completed ? nil : $0 } }
    }
}
