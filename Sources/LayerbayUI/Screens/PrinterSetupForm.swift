#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The data of the new printer. After a search only the access code is missing.
    struct SetupForm: View {
        static let codeField = "code"

        let store: PrinterSetupStore
        /// The keyboard must not cover the field of the code.
        let onCodeFocus: () -> Void

        var state: PrinterSetupState {
            store.state
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.large) {
                if state.isExposed {
                    Banner(text: L(
                        "This address has no encryption. Other people can read the access code on the way.",
                    ))
                }
                if state.problem == .refused {
                    Banner(text: PrinterSetupProblem.refused.message, tone: .danger)
                }
                if state.showsDetails {
                    details
                } else {
                    SelectedPrinter(state: state) { store.send(.editDetails) }
                }
                code
                help
            }
        }

        @ViewBuilder var details: some View {
            field(L("Name"), state.name, prompt: L("Workshop"), .text) { .setName($0) }
            VStack(alignment: .leading, spacing: Space.tiny) {
                field(
                    L("Address of the printer"), state.address, prompt: "192.168.1.40", .url,
                    isWrong: state.problem == .address,
                ) { .setAddress($0) }
                if state.problem == .address {
                    Text(PrinterSetupProblem.address.message).role(.small, .danger)
                }
            }
            VStack(alignment: .leading, spacing: Space.tiny) {
                field(L("Serial number"), state.serial, .serial) { .setSerial($0) }
                Text(L("The display of the printer shows the serial number in the information about the device."))
                    .role(.small, .muted)
            }
        }

        var code: some View {
            VStack(alignment: .leading, spacing: Space.tiny) {
                // The usual length is a hint. The server also takes a different one.
                field(
                    L("Access code"), state.code.value, prompt: L("Usually 8 characters"), .hidden,
                    note: state.code.isEmpty ? "" : String(state.code.value.count),
                    isWrong: state.problem == .wrongCode, onFocus: onCodeFocus,
                ) { .setCode($0) }
                if state.problem == .wrongCode {
                    Text(PrinterSetupProblem.wrongCode.message).role(.small, .danger)
                }
                Text(L("The app sends the access code to your server and does not keep it.")).role(.small, .muted)
            }
            .id(Self.codeField)
        }

        var help: some View {
            AdaptiveRow(spacing: Space.medium) {
                CodeDisplay()
                Text(L("Find the code on the display of the printer: in the network settings, near the LAN mode."))
                    .role(.small, .muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Space.medium)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
        }

        func field(
            _ name: String, _ text: String, prompt: String = "", _ kind: InputField.Kind, note: String = "",
            isWrong: Bool = false, onFocus: @escaping () -> Void = {},
            _ action: @escaping (String) -> PrinterSetupAction,
        ) -> some View {
            InputField(
                name, text: text, prompt: prompt, kind: kind, note: note, isWrong: isWrong,
                onSubmit: { store.send(.submit) }, onFocus: onFocus,
                onChange: { store.send(action($0)) },
            )
        }
    }

    /// The main actions from the form to the result.
    struct SetupActions: View {
        let store: PrinterSetupStore

        var state: PrinterSetupState {
            store.state
        }

        var body: some View {
            switch state.page {
            case .form:
                PillButton(title: L("Check and add")) { store.send(.submit) }.disabled(!state.canSubmit)
            case .checking:
                if state.isCreating {
                    Text(L("Wait for the answer of the server.")).role(.small, .muted)
                        .frame(minHeight: Target.height)
                } else {
                    PillButton(title: L("Stop the check"), kind: .normal) { store.send(.stopCheck) }
                }
            case .problem:
                if state.problem == .sameSerial {
                    PillButton(title: L("Open the printer")) { store.send(.finish) }
                } else {
                    PillButton(title: L("Check again")) { store.send(.submit) }.disabled(!state.canSubmit)
                }
                QuietButton(L("Change the data")) { store.send(.editDetails) }
            case .added:
                PillButton(title: L("Open the printer")) { store.send(.finish) }
                QuietButton(L("To the list of printers")) { store.send(.close) }
            default: EmptyView()
            }
        }
    }

    /// The printer that the person selected.
    struct SelectedPrinter: View {
        let state: PrinterSetupState
        var onChange: (() -> Void)?

        var body: some View {
            AdaptiveRow(spacing: Space.medium) {
                Image("PrinterClosed", bundle: .module).resizable().scaledToFit().frame(width: 52, height: 49)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(state.name).role(.label)
                    Text(state.place).role(.small, .muted)
                    Text(state.serial).role(.small, .muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .spokenAsOne()
                if let onChange {
                    Button(action: onChange) {
                        Text(L("Change")).role(.label, .accent).frame(minHeight: Target.height).wholeArea()
                    }
                    .pressable()
                }
            }
            .padding(Space.medium)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
        }
    }

    extension PrinterSetupState {
        /// The model and the address in one line.
        var place: String {
            [model, address].compactMap(\.self).joined(separator: " · ")
        }
    }

    /// The server checks the connection and the code in one request, so there are only two steps.
    struct SetupCheck: View {
        let state: PrinterSetupState

        var body: some View {
            SetupMessage(
                title: state.isCreating ? L("The server adds the printer") : L("The server checks the printer"),
                text: "\(state.name) · \(state.address)",
            ) { PrinterArt(sign: .network(isActive: true)) }
            VStack(alignment: .leading, spacing: Space.small) {
                CheckStep(number: 1, text: L("Connection and access code"), isDone: state.isCreating)
                if !state.isCreating {
                    VStack(alignment: .leading, spacing: Space.tiny) {
                        ProgressView(value: min(Double(state.seconds) / Double(PrinterSetupModel.checkSeconds), 1))
                            .tint(Color.app(.accent))
                        Text(L(
                            "%1 s, at most about %2 s", String(state.seconds),
                            String(PrinterSetupModel.checkSeconds),
                        ))
                        .role(.small, .muted).steadyDigits()
                    }
                    // Below the text of the step, not below its mark.
                    .padding(.leading, CheckStep.mark + Space.medium)
                    .accessibilityHidden(true)
                }
                CheckStep(number: 2, text: L("New printer on the server"), isDone: false, isNext: !state.isCreating)
            }
            .padding(Space.regular)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
        }
    }

    struct CheckStep: View {
        static let mark = 28.0

        let number: Int
        let text: String
        let isDone: Bool
        var isNext = false

        var body: some View {
            HStack(spacing: Space.medium) {
                Group {
                    if isDone {
                        IconView(.check).role(.heading, .accent)
                    } else if isNext {
                        Text(String(number)).role(.detail, .muted)
                    } else {
                        ProgressView()
                    }
                }
                .frame(width: Self.mark, height: Self.mark)
                Text(text).role(isNext ? .body : .label, isNext ? .muted : .text)
            }
            .frame(minHeight: 36)
            .spokenAsOne()
        }
    }

    /// The check found a problem that is not in one field.
    struct SetupProblem: View {
        let state: PrinterSetupState

        var body: some View {
            if let problem = state.problem {
                SetupMessage(title: problem.title, text: problem.message) {
                    SignCircle(
                        icon: problem == .noAnswer ? .wifi : .warning,
                        tone: [.sameSerial, .uncertain].contains(problem) ? .warning : .danger,
                    )
                }
                SelectedPrinter(state: state)
                if problem == .noAnswer {
                    HintList([
                        (.power, L("Make sure that the printer is on.")),
                        (.wifi, L("Compare the address with the display of the printer.")),
                    ])
                }
            }
        }
    }

    struct SetupResult: View {
        let state: PrinterSetupState

        var body: some View {
            SetupMessage(title: L("The printer is added"), text: L("%1 is on your server now.", state.name)) {
                PrinterArt(sign: .done)
            }
            if !state.warnings.isEmpty {
                VStack(spacing: Space.small) {
                    ForEach(state.warnings, id: \.self) { Banner(text: $0.message) }
                }
            }
        }
    }
#endif
