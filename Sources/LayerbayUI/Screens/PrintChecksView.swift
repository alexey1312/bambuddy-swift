#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension PrintCheck {
        var word: String {
            switch self {
            case .firstLayer: L("First layer")
            case .spaghetti: L("“Spaghetti”")
            }
        }

        var detail: String {
            switch self {
            case .firstLayer: L("Looks for defects after the first layer.")
            case .spaghetti: L("Looks for loose filament in place of the print.")
            }
        }
    }

    extension CheckSensitivity {
        var word: String {
            switch self {
            case .low: L("Low level")
            case .medium: L("Medium level")
            case .high: L("High level")
            }
        }
    }

    /// The checks on the page of a printer.
    struct ChecksRow: View {
        let store: PrinterDetailStore

        var status: PrinterStatus {
            store.state.status
        }

        var words: String {
            if status.phase == .offline {
                return L("Not available while the printer is offline")
            }
            let names = PrintCheck.allCases.filter { status.checks?.isOn($0) == true }.map(\.word)
            return names.isEmpty ? L("Off") : names.joined(separator: " · ")
        }

        var body: some View {
            // The server sends no checks of an offline printer.
            if status.checks != nil || status.phase == .offline {
                Button { store.send(.openPanel(.checks)) } label: {
                    HStack(spacing: Space.medium) {
                        IconView(.layers).role(.heading, .muted).frame(width: 32)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L("Checks of the printer")).role(.label)
                            Text(words).role(.small, .muted).multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        if status.phase != .offline {
                            IconView(.chevron).role(.small, .muted)
                        }
                    }
                    .padding(Space.medium)
                    .frame(minHeight: Target.height)
                    .background(Color.app(.group))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                    .spokenAsOne()
                }
                .pressable()
                .disabled(status.phase == .offline)
            }
        }
    }

    struct ChecksPanel: View {
        let store: PrinterDetailStore
        let watch: WatchStore

        var state: PrinterDetailState {
            store.state
        }

        var body: some View {
            PanelTitle(
                title: L("Checks of the printer"),
                detail: L("The printer looks at the print itself. It can pause the print when it finds a problem."),
            )
            VStack(alignment: .leading, spacing: Space.large) {
                ForEach(PrintCheck.allCases) { check in
                    row(check)
                }
                if state.isOn(.spaghetti) {
                    sensitivity
                }
            }
            Text(L("Not each model has these checks. The printer needs some seconds to confirm a change."))
                .role(.small, .muted)
            if watch.state.verdict(state.snapshot.id) != nil {
                VStack(alignment: .leading, spacing: Space.small) {
                    Text(L("Your Bambuddy server watches this print too. This is a different check."))
                        .role(.detail, .muted)
                    PillButton(title: L("AI watches the print"), icon: .eye, kind: .normal) {
                        store.send(.openPanel(.watch))
                    }
                }
            }
        }

        func row(_ check: PrintCheck) -> some View {
            HStack(spacing: Space.medium) {
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(check.word).role(.label)
                    Text(check.detail).role(.detail, .muted)
                }
                Spacer(minLength: 0)
                if state.isChanging(check) {
                    ProgressView()
                }
                Toggle(check.word, isOn: Binding(
                    get: { state.isOn(check) }, set: { store.send(.setCheck(check, $0)) },
                ))
                .toggleStyle(.switch)
                .labelsHidden()
                .disabled(state.command != nil)
            }
            .frame(minHeight: Target.height)
        }

        var sensitivity: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Sensitivity")).role(.label)
                Picker(L("Sensitivity"), selection: Binding(
                    get: { state.sensitivity }, set: { store.send(.setSensitivity($0)) },
                )) {
                    ForEach(CheckSensitivity.allCases) { level in
                        Text(level.word).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(state.command != nil)
                Text(L("The check of the waste chute uses this sensitivity too.")).role(.small, .muted)
            }
        }
    }
#endif
