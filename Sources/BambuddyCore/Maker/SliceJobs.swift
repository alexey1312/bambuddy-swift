import BambuddyAPI
import Foundation
import ReflexKit

/// The slice jobs on the server. A job continues when its card closes.
extension ImportModel {
    /// Each file has its own job. A new card does not end the job of the last one.
    static func job(_ file: Int) -> String {
        "job \(file)"
    }

    /// A sliced file has its time and its weight. An error here is not an error of the slice.
    static func answer(
        _ file: Int, _ result: Result<SliceJob, APIError>, _ client: BambuddyClient,
    ) async -> ImportMessage {
        guard case let .success(job) = result, job.phase == .completed, let sliced = job.file else {
            return .job(file: file, result, nil)
        }
        return await .job(file: file, result, try? client.file(sliced.id))
    }

    func follow(
        _ state: inout ImportState, _ file: Int, _ result: Result<SliceJob, APIError>, _ details: StoredFile?,
    ) -> Effect<ImportMessage> {
        guard let work = state.works[file] else { return .none }
        if case let .success(job) = result, job.phase == .waiting || job.phase == .running {
            state.works[file]?.job = job
            if state.file?.id == file {
                state.isBusy = false
                state.job = job
            }
            return .run(id: Self.job(file)) { [client, clock] send in
                while await (try? clock.sleep(Self.jobInterval)) != nil {
                    let next = await attempt { try await client.sliceJob(job.id) }
                    // A short gap in the network does not end the job on the server.
                    if case .failure(.unreachable) = next { continue }
                    await send(Self.answer(file, next, client))
                    return
                }
            }
        }
        state.works[file] = nil
        let end = SliceResult(work, result, details)
        guard state.file?.id == file else {
            return .run { [weak self] _ in self?.onResult?(end) }
        }
        state.isBusy = false
        state.job = try? result.get()
        state.sliced = end.sliced
        state.seconds = end.seconds
        state.grams = end.grams
        state.hasIgnoredProfiles = end.hasIgnoredProfiles
        state.error = end.error ?? state.error
        return .none
    }
}
