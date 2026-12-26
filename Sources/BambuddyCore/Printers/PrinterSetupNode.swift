import BambuddyAPI
import ReflexKit

extension AccountModel: IntrospectionProviding {
    private struct Shown: Encodable {
        let step: AccountState.Step
        let username: String
        let account: String?
        let hasPassword, hasCode, isBusy, isExpired, isLocked, canContinue: Bool
        let error: UserError?
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "account",
            state: Shown(
                step: state.step, username: state.username, account: state.account,
                hasPassword: !state.password.isEmpty, hasCode: !state.code.isEmpty, isBusy: state.isBusy,
                isExpired: state.isExpired, isLocked: state.isLocked, canContinue: state.canContinue,
                error: state.error,
            ),
            actions: [
                IntrospectionAction("setUsername", "text", String.self) { self.send(.setUsername($0)) },
                IntrospectionAction("setPassword", "text", String.self) { self.send(.setPassword($0)) },
                IntrospectionAction("signIn") { self.send(.signIn) },
                IntrospectionAction("setAuthenticatorCode", "text", String.self) {
                    self.send(.setAuthenticatorCode($0))
                },
                IntrospectionAction("verify") { self.send(.verify) },
                IntrospectionAction("cancel") { self.send(.cancel) },
            ],
        )
    }
}

extension PrinterSetupModel: IntrospectionProviding {
    private struct Shown: Encodable {
        struct Found: Encodable {
            let name, address: String
            let hasSerial, isAdded: Bool
        }

        let step: PrinterSetupState.Step
        let page: PrinterSetupState.Page
        let seconds: Int
        let showsDetails, isCreating: Bool
        let isContainer, isSubnetWrong, isSearching, hasSearched, isBusy, isExposed, canSubmit, hasCode: Bool
        let subnet, name, address, serial: String
        let model: String?
        let scanned: Int?
        let found: [Found]
        let problem: PrinterSetupProblem?
        let error: UserError?
        let warnings: [PrinterCheck.Warning]
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "setup",
            state: Shown(
                step: state.step, page: state.page, seconds: state.seconds, showsDetails: state.showsDetails,
                isCreating: state.isCreating, isContainer: state.isContainer, isSubnetWrong: state.isSubnetWrong,
                isSearching: state.isSearching, hasSearched: state.hasSearched, isBusy: state.isBusy,
                isExposed: state.isExposed, canSubmit: state.canSubmit, hasCode: !state.code.isEmpty,
                subnet: state.subnet, name: state.name, address: state.address, serial: state.serial,
                model: state.model, scanned: state.progress?.scanned,
                found: state.found.map {
                    .init(name: $0.name, address: $0.address, hasSerial: $0.serial != nil, isAdded: $0.isAdded)
                },
                problem: state.problem, error: state.error, warnings: state.warnings,
            ),
            actions: [
                IntrospectionAction("retry") { self.send(.retry) },
                IntrospectionAction("setSubnet", "text", String.self) { self.send(.setSubnet($0)) },
                IntrospectionAction("search") { self.send(.search) },
                IntrospectionAction("stopSearch") { self.send(.stopSearch) },
                IntrospectionAction("select", "text", String.self) { self.send(.select($0)) },
                IntrospectionAction("enterByHand") { self.send(.enterByHand) },
                IntrospectionAction("setName", "text", String.self) { self.send(.setName($0)) },
                IntrospectionAction("setAddress", "text", String.self) { self.send(.setAddress($0)) },
                IntrospectionAction("setSerial", "text", String.self) { self.send(.setSerial($0)) },
                IntrospectionAction("setCode", "text", String.self) { self.send(.setCode($0)) },
                IntrospectionAction("editDetails") { self.send(.editDetails) },
                IntrospectionAction("submit") { self.send(.submit) },
                IntrospectionAction("stopCheck") { self.send(.stopCheck) },
                IntrospectionAction("back") { self.send(.back) },
                IntrospectionAction("finish") { self.send(.finish) },
            ],
            // The sign-in is in this screen and also needs them.
            lentActions: [
                IntrospectionAction("openServerPage") { self.send(.openServerPage) },
                IntrospectionAction("closeSetup") { self.send(.close) },
            ],
            child: account.state.step == .closed ? nil : account.introspectionNode,
        )
    }
}
