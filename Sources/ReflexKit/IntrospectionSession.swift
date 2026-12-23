import Foundation

public struct IntrospectionActionListing: Codable, Equatable, Sendable {
    public let name: String
    public let input: [IntrospectionField]
    /// The node that gives the action.
    public let from: String
}

/// The focused screen as a tool sees it.
public struct IntrospectionScreen: Codable, Equatable, Sendable {
    public let name: String
    /// The names from the root to the focused screen.
    public let path: [String]
    public let state: JSONValue
    public let actions: [IntrospectionActionListing]
}

/// One request line of a tool.
public struct IntrospectionRequest: Codable, Equatable, Sendable {
    public enum Command: String, Codable, Sendable {
        case list = "ls"
        case perform = "do"
    }

    public let command: Command
    public let action: String?
    public let input: JSONValue?

    public init(command: Command, action: String? = nil, input: JSONValue? = nil) {
        self.command = command
        self.action = action
        self.input = input
    }
}

/// One answer line to a tool.
public struct IntrospectionResponse: Codable, Equatable, Sendable {
    public let ok: Bool
    public let screen: IntrospectionScreen?
    public let error: String?
}

/// Reads the focused screen of a node tree and calls its actions.
@MainActor
public final class IntrospectionSession {
    private let root: @MainActor () -> IntrospectionNode

    public init(_ provider: some IntrospectionProviding) {
        root = { provider.introspectionNode }
    }

    public func screen() -> IntrospectionScreen {
        let chain = chain()
        let focused = chain[chain.count - 1]
        return IntrospectionScreen(
            name: focused.name,
            path: chain.map(\.name),
            state: focused.state,
            actions: available(in: chain).map {
                IntrospectionActionListing(name: $0.action.name, input: $0.action.input, from: $0.owner)
            },
        )
    }

    /// The state of the node `name` in the chain, also if a deeper screen has the focus.
    public func state(of name: String) -> JSONValue? {
        chain().last { $0.name == name }?.state
    }

    public func perform(_ action: String, input: JSONValue? = nil) throws {
        let actions = available(in: chain())
        guard let match = actions.first(where: { $0.action.name == action }) else {
            throw IntrospectionError.unknownAction(action, available: actions.map(\.action.name))
        }
        try match.action(input)
    }

    /// Answers one line of JSON with one line of JSON.
    public func respond(toLine line: Data) -> Data {
        var failure: String?
        do {
            let request = try JSONDecoder().decode(IntrospectionRequest.self, from: line)
            if request.command == .perform {
                try perform(request.action ?? "", input: request.input)
            }
        } catch {
            failure = String(describing: error)
        }
        let response = IntrospectionResponse(ok: failure == nil, screen: screen(), error: failure)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(response)) ?? Data(#"{"ok":false}"#.utf8)
    }

    private func chain() -> [IntrospectionNode] {
        var chain = [root()]
        while let child = chain[chain.count - 1].child {
            chain.append(child)
        }
        return chain
    }

    /// The actions of the focused screen, then the lent actions from the nearest container to the root.
    private func available(in chain: [IntrospectionNode]) -> [(action: IntrospectionAction, owner: String)] {
        let focused = chain[chain.count - 1]
        var result = focused.actions.map { (action: $0, owner: focused.name) }
        for node in chain.reversed() {
            for action in node.lentActions where !result.contains(where: { $0.action.name == action.name }) {
                result.append((action: action, owner: node.name))
            }
        }
        return result
    }
}
