import BambuddyAPI
import ReflexKit

extension ConnectionModel: IntrospectionProviding {
    private struct Shown: Encodable {
        let step: ConnectionState.Step
        let address, username: String
        let method: ConnectionState.Method
        let tailnet: String?
        let hasPassword, hasKey, hasCode, isBusy, isExposed, sessionEnded, canContinue: Bool
        let hasPairingCode, hasNetwork, isChecking, isFormOpen: Bool
        let error: UserError?
        let servers: [ServerEntry]
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "connection",
            state: Shown(
                step: state.step, address: state.address, username: state.username, method: state.method,
                tailnet: tailnet.map { "\($0.state.status)" }, hasPassword: !state.password.isEmpty,
                hasKey: !state.key.isEmpty, hasCode: !state.code.isEmpty,
                isBusy: state.isBusy, isExposed: state.isExposed, sessionEnded: state.sessionEnded,
                canContinue: state.canContinue, hasPairingCode: state.offer != nil, hasNetwork: state.hasNetwork,
                isChecking: state.isChecking, isFormOpen: state.isFormOpen, error: state.error,
                servers: state.servers,
            ),
            actions: [
                IntrospectionAction("showForm", "isOpen", Bool.self) { self.send(.showForm($0)) },
                IntrospectionAction("setAddress", "text", String.self) { self.send(.setAddress($0)) },
                IntrospectionAction("setName", "text", String.self) { self.send(.setName($0)) },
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
                IntrospectionAction("openServer", "address", String.self) { self.send(.openServer($0)) },
                IntrospectionAction("setControl", "address", String.self) {
                    self.tailnet?.send(.setOwnControl(!$0.isEmpty))
                    self.tailnet?.send(.setControl($0))
                },
                IntrospectionAction("joinTailnet") { self.tailnet?.send(.join(host: self.state.host)) },
                IntrospectionAction("leaveTailnet") { self.tailnet?.send(.leave) },
            ],
        )
    }
}
