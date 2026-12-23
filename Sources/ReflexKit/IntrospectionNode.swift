import Foundation

/// One field in the input of an action.
public struct IntrospectionField: Codable, Equatable, Sendable {
    public let name: String
    public let type: String

    public init(_ name: String, _ type: String) {
        self.name = name
        self.type = type
    }
}

public enum IntrospectionError: Error, Equatable, Sendable {
    case unknownAction(String, available: [String])
    case invalidInput(action: String, message: String)
}

/// An action of a node. It decodes its input and calls `send`, and does nothing more.
@MainActor
public struct IntrospectionAction {
    public let name: String
    public let input: [IntrospectionField]
    private let run: @MainActor (JSONValue?) throws -> Void

    public init(_ name: String, perform: @escaping @MainActor () -> Void) {
        self.name = name
        input = []
        run = { _ in perform() }
    }

    public init<Value: Decodable>(
        _ name: String,
        _ field: String,
        _ type: Value.Type,
        perform: @escaping @MainActor (Value) -> Void,
    ) {
        self.name = name
        input = [IntrospectionField(field, String(describing: type))]
        run = { value in
            guard let member = value?[field] else {
                throw IntrospectionError.invalidInput(action: name, message: "The field \(field) is missing.")
            }
            let decoded: Value
            do {
                decoded = try member.decode(type)
            } catch {
                throw IntrospectionError.invalidInput(action: name, message: "The field \(field) is not a \(type).")
            }
            perform(decoded)
        }
    }

    func callAsFunction(_ value: JSONValue?) throws {
        try run(value)
    }
}

/// The view of a screen for a tool or a test. A model builds a new node for each request.
@MainActor
public struct IntrospectionNode {
    public let name: String
    public let state: JSONValue
    public let actions: [IntrospectionAction]
    /// The actions that a container gives to the screens in it, for example a change of the section.
    public let lentActions: [IntrospectionAction]
    private let children: [IntrospectionNode]

    public var child: IntrospectionNode? {
        children.first
    }

    public init(
        name: String,
        state: some Encodable,
        actions: [IntrospectionAction] = [],
        lentActions: [IntrospectionAction] = [],
        child: IntrospectionNode? = nil,
    ) {
        self.name = name
        do {
            self.state = try JSONValue(encoding: state)
        } catch {
            self.state = .object(["introspectionError": .string(String(describing: error))])
        }
        self.actions = actions
        self.lentActions = lentActions
        children = child.map { [$0] } ?? []
    }
}

/// A model gives its node in a separate `…+Introspection.swift` file.
@MainActor
public protocol IntrospectionProviding {
    var introspectionNode: IntrospectionNode { get }
}
