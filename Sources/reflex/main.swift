import BambuddyAPI
import BambuddyCore
import Foundation
import ReflexKit

#if DEBUG
    import ReflexServer

    // Usage:
    //   reflex serve [ADDRESS]      runs the core without an interface, on the demo or on a real server without a login
    //   reflex ls                   shows the screen
    //   reflex do ACTION [JSON]     does an action
    //
    // REFLEX_PORT selects a debug app on 127.0.0.1; REFLEX_SOCKET selects a different socket.

    let environment = ProcessInfo.processInfo.environment
    let endpoint: IntrospectionEndpoint = environment["REFLEX_PORT"].flatMap(UInt16.init).map { .tcp(port: $0) }
        ?? .unix(path: environment["REFLEX_SOCKET"] ?? "/tmp/layerbay-reflex.sock")

    func fail(_ text: String) -> Never {
        FileHandle.standardError.write(Data((text + "\n").utf8))
        exit(1)
    }

    func ask(_ request: IntrospectionRequest) {
        do {
            let line = try JSONEncoder().encode(request)
            let answer = try IntrospectionClient.send(line, to: endpoint)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let value = try JSONDecoder().decode(JSONValue.self, from: answer)
            try print(String(decoding: encoder.encode(value), as: UTF8.self))
            if value["ok"] != .bool(true) {
                exit(1)
            }
        } catch {
            fail("No answer from \(endpoint): \(error). Is `reflex serve` or a debug app running?")
        }
    }

    let arguments = Array(CommandLine.arguments.dropFirst())
    switch arguments.first {
    case "serve":
        var saved = ServerAddress("http://demo.local").map {
            SavedSession(address: $0, credential: Credential.none, isDemo: true)
        }
        if arguments.count > 1 {
            guard let address = ServerAddress(arguments[1]) else { fail("Not a server address: \(arguments[1])") }
            saved = SavedSession(address: address, credential: Credential.none)
        }
        let app = AppModel(services: AppServices(store: MemorySessionStore(saved)))
        let session = IntrospectionSession(app)
        app.send(.start)
        do {
            try IntrospectionServer(endpoint: endpoint) { await session.respond(toLine: $0) }.start()
        } catch {
            fail("The server did not start: \(error)")
        }
        print("Ready on \(endpoint)")
        while true {
            try await Task.sleep(for: .seconds(3600))
        }
    case "ls":
        ask(IntrospectionRequest(command: .list))
    case "do" where arguments.count >= 2:
        let input = arguments.count > 2
            ? try? JSONDecoder().decode(JSONValue.self, from: Data(arguments[2].utf8)) : nil
        if arguments.count > 2, input == nil {
            fail("The input is not JSON: \(arguments[2])")
        }
        ask(IntrospectionRequest(command: .perform, action: arguments[1], input: input))
    default:
        fail("Usage: reflex serve [ADDRESS] | ls | do ACTION [JSON]")
    }
#else
    print("The introspection is not in a Release build.")
#endif
