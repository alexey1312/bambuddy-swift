import Foundation

/// What the server permits to an account or to an API key.
public enum AccountRights: Equatable, Sendable {
    public enum Right: String, Sendable {
        case createPrinter = "printers:create"
        case findPrinters = "discovery:scan"
        case createProject = "projects:create"
        case changeProject = "projects:update"
        case deleteProject = "projects:delete"
        /// Also the connection of a folder with a project.
        case changeLibrary = "library:update_all"
    }

    /// The server gave no list. Its answer to a request decides.
    case unknown
    /// The server has no sign-in.
    case everything
    case list(Set<String>)

    public func allows(_ right: Right) -> Bool {
        if case let .list(rights) = self { rights.contains(right.rawValue) } else { true }
    }
}

public extension BambuddyClient {
    /// A refusal does not end the session: a server without a sign-in also refuses this request.
    func rights() async throws -> AccountRights {
        guard credential != .none else { return .everything }
        do {
            let answer = try await exchange(request("GET", "auth/me"), endsSession: false)
            return try decode(RightsPayload.self, from: answer.body).rights
        } catch APIError.unauthorized {
            guard try await !authStatus().isEnabled else { throw APIError.unauthorized }
            return .everything
        }
    }
}

private struct RightsPayload: Decodable {
    let rights: AccountRights

    init(from decoder: any Decoder) throws {
        let names = try LenientContainer(decoder).value("permissions", [String].self)
        rights = names.map { .list(Set($0)) } ?? .unknown
    }
}
