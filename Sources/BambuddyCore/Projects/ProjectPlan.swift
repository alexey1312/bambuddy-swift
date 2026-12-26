import BambuddyAPI
import Foundation
import ReflexKit

/// The queue and the past of the opened project. A value is nil when the account may not read it.
public struct ProjectPlan: Codable, Equatable, Sendable {
    public var queue: [QueueItem]?
    public var events: [ProjectEvent]?
    public var folders: [LibraryFolder]?
    /// The files in these folders.
    public var files: [StoredFile]?
    /// The good prints of each file.
    public var counts: [Int: Int] = [:]
    /// The currency of the costs, for example `EUR`.
    public var currency: String?

    public init() {}
}

public extension ProjectsState {
    /// The sub-projects of the opened project.
    var children: [Project] {
        projects.filter { $0.parentID == opened && opened != nil }
    }

    var parent: Project? {
        parent(of: openedProject)
    }

    func parent(of project: Project?) -> Project? {
        projects.first { $0.id == project?.parentID }
    }

    /// The projects that can be above this one: not the project itself and nothing below it.
    func parents(for project: Project?) -> [Project] {
        var below: Set<Int> = []
        var next = project.map { [$0.id] } ?? []
        while let id = next.popLast() {
            if below.insert(id).inserted {
                next += projects.filter { $0.parentID == id }.map(\.id)
            }
        }
        return projects.filter { !below.contains($0.id) && ($0.status == .active || $0.id == project?.parentID) }
    }
}

extension ProjectsModel {
    func loadPlan(_ id: Int, _ plan: ProjectPlan) -> Effect<ProjectsMessage> {
        .run(id: "plan") { [client] send in
            var plan = plan
            // Each of these answers can need its own right. The page works without them.
            async let queue = try? client.queue(ofProject: id)
            async let events = try? client.events(ofProject: id)
            async let folders = try? client.folders().filter { $0.projectID == id }
            async let files = try? client.files(ofProject: id)
            async let counts = try? client.printCounts(ofProject: id)
            if plan.currency == nil {
                plan.currency = try? await client.currency()
            }
            plan.queue = await queue ?? plan.queue
            plan.events = await events ?? plan.events
            plan.folders = await folders ?? plan.folders
            plan.files = await files ?? plan.files
            plan.counts = await counts ?? plan.counts
            guard !Task.isCancelled else { return }
            send(.plan(id, plan))
        }
    }
}
