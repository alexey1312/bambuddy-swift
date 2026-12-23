import BambuddyAPI
import ReflexKit

// A node shows the state and passes actions to `send`. It has no logic and it shows no secret.

extension AppModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        let route = switch state.route {
        case .starting: "starting"
        case .connection: "connection"
        case .main: "main"
        }
        return IntrospectionNode(
            name: "app",
            state: ["route": route],
            actions: [IntrospectionAction("start") { self.send(.start) }],
            lentActions: [
                IntrospectionAction("enterForeground") { self.send(.enterForeground) },
                IntrospectionAction("enterBackground") { self.send(.enterBackground) },
            ],
            child: connection?.introspectionNode ?? main?.introspectionNode,
        )
    }
}

extension ConnectionModel: IntrospectionProviding {
    private struct Shown: Encodable {
        let step: ConnectionState.Step
        let address, username: String
        let method: ConnectionState.Method
        let hasPassword, hasKey, hasCode, isBusy, isExposed, sessionEnded, canContinue: Bool
        let error: UserError?
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "connection",
            state: Shown(
                step: state.step, address: state.address, username: state.username, method: state.method,
                hasPassword: !state.password.isEmpty, hasKey: !state.key.isEmpty, hasCode: !state.code.isEmpty,
                isBusy: state.isBusy, isExposed: state.isExposed, sessionEnded: state.sessionEnded,
                canContinue: state.canContinue, error: state.error,
            ),
            actions: [
                IntrospectionAction("setAddress", "text", String.self) { self.send(.setAddress($0)) },
                IntrospectionAction("connect") { self.send(.connect) },
                IntrospectionAction("selectMethod", "method", ConnectionState.Method.self) {
                    self.send(.selectMethod($0))
                },
                IntrospectionAction("setUsername", "text", String.self) { self.send(.setUsername($0)) },
                IntrospectionAction("setPassword", "text", String.self) { self.send(.setPassword($0)) },
                IntrospectionAction("setKey", "text", String.self) { self.send(.setKey($0)) },
                IntrospectionAction("signIn") { self.send(.signIn) },
                IntrospectionAction("setCode", "text", String.self) { self.send(.setCode($0)) },
                IntrospectionAction("verifyCode") { self.send(.verifyCode) },
                IntrospectionAction("back") { self.send(.back) },
                IntrospectionAction("startDemo") { self.send(.startDemo) },
            ],
        )
    }
}

extension MainModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        let child = if state.isSettingsOpen {
            settings.introspectionNode
        } else {
            switch state.section {
            case .printers: printers.introspectionNode
            case .queue: queue.introspectionNode
            case .archive: archive.introspectionNode
            case .filament: filament.introspectionNode
            }
        }
        return IntrospectionNode(
            name: "main",
            state: state,
            lentActions: [
                IntrospectionAction("selectSection", "section", Section.self) { self.send(.selectSection($0)) },
                IntrospectionAction("openSettings") { self.send(.openSettings) },
                IntrospectionAction("closeSettings") { self.send(.closeSettings) },
            ],
            child: child,
        )
    }
}

extension SettingsModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "settings", state: state, actions: [IntrospectionAction("signOut") { self.send(.signOut) }],
        )
    }
}

extension PrinterListModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "printers",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("openPrinter", "id", Int.self) { self.send(.openPrinter($0)) },
            ],
            lentActions: [IntrospectionAction("closePrinter") { self.send(.closePrinter) }],
            child: detail?.introspectionNode,
        )
    }
}

extension PrinterDetailModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "printer",
            state: state,
            actions: [
                IntrospectionAction("pause") { self.send(.pause) },
                IntrospectionAction("resume") { self.send(.resume) },
                IntrospectionAction("requestStop") { self.send(.requestStop) },
                IntrospectionAction("confirmStop") { self.send(.confirmStop) },
                IntrospectionAction("cancelStop") { self.send(.cancelStop) },
                IntrospectionAction("setLight", "isOn", Bool.self) { self.send(.setLight($0)) },
                IntrospectionAction("setSpeed", "speed", PrintSpeed.self) { self.send(.setSpeed($0)) },
                IntrospectionAction("setNozzle", "target", Int.self) { self.send(.setNozzle($0)) },
                IntrospectionAction("setBed", "target", Int.self) { self.send(.setBed($0)) },
                IntrospectionAction("clearPlate") { self.send(.clearPlate) },
                IntrospectionAction("clearProblems") { self.send(.clearProblems) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}

extension QueueModel: IntrospectionProviding {
    private struct Move: Decodable {
        let id, to: Int
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "queue",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("start", "id", Int.self) { self.send(.start($0)) },
                IntrospectionAction("move", "item", Move.self) { self.send(.move(id: $0.id, to: $0.to)) },
                IntrospectionAction("requestRemoval", "id", Int.self) { self.send(.requestRemoval($0)) },
                IntrospectionAction("confirmRemoval") { self.send(.confirmRemoval) },
                IntrospectionAction("cancelRemoval") { self.send(.cancelRemoval) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}

extension ArchiveModel: IntrospectionProviding {
    private struct Mark: Decodable {
        let id: Int
        let isFavorite: Bool
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "archive",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("loadMore") { self.send(.loadMore) },
                IntrospectionAction("search", "text", String.self) { self.send(.search($0)) },
                IntrospectionAction("setFavorite", "print", Mark.self) {
                    self.send(.setFavorite(id: $0.id, $0.isFavorite))
                },
                IntrospectionAction("openPrint", "id", Int.self) { self.send(.openPrint($0)) },
                IntrospectionAction("closePrint") { self.send(.closePrint) },
                IntrospectionAction("requestPrintAgain") { self.send(.requestPrintAgain) },
                IntrospectionAction("selectPrinter", "id", Int.self) { self.send(.selectPrinter($0)) },
                IntrospectionAction("confirmPrintAgain") { self.send(.confirmPrintAgain) },
                IntrospectionAction("cancelPrintAgain") { self.send(.cancelPrintAgain) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}

extension FilamentModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "filament",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("showLowOnly", "isOn", Bool.self) { self.send(.showLowOnly($0)) },
                IntrospectionAction("search", "text", String.self) { self.send(.search($0)) },
            ],
        )
    }
}
