#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension FirmwareState {
        var line: String {
            switch news {
            case .loading: L("Looking for a newer version…")
            case .newer: L("Version %1 is available", info?.latest ?? "")
            case .current: L("The server knows no newer version")
            case .off: L("The server does not look for a newer version")
            case .unknown: L("The server does not know the newest version")
            }
        }
    }

    /// The firmware on the page of a printer.
    struct FirmwareRow: View {
        let printer: PrinterDetailStore
        let store: FirmwareStore

        var state: FirmwareState {
            store.state
        }

        var body: some View {
            if let version = state.version {
                Button { printer.send(.openPanel(.firmware)) } label: {
                    HStack(spacing: Space.medium) {
                        IconView(.printers).role(.heading, state.news == .newer ? .accent : .muted).frame(width: 32)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(L("Firmware %1", version)).role(.label)
                            Text(state.line).role(.small, state.news == .newer ? .accent : .muted)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        IconView(.chevron).role(.small, .muted)
                    }
                    .padding(Space.medium)
                    .frame(minHeight: Target.height)
                    .background(Color.app(.group))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
                    .spokenAsOne()
                }
                .pressable()
            }
        }
    }

    struct FirmwarePanel: View {
        let store: FirmwareStore

        var state: FirmwareState {
            store.state
        }

        var body: some View {
            PanelTitle(title: L("Firmware"), detail: state.line)
            VStack(spacing: 0) {
                FactRow(name: L("On the printer"), value: state.version ?? "—")
                if let latest = state.info?.latest {
                    FactRow(name: L("Newest version"), value: latest)
                }
            }
            if state.news == .newer {
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(L("Install it on the display of the printer")).role(.heading)
                    Text(L("Open the settings on the display and find the firmware. The app cannot install it."))
                        .role(.detail)
                    Text(L("A new firmware can change how other programs reach the printer. Read the notes first."))
                        .role(.detail, .muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Space.regular)
                .background(Color.app(.tint))
                .clipShape(RoundedRectangle(cornerRadius: Radius.large))
            }
            if let latest = state.info?.latest {
                notes(latest)
            }
        }

        func notes(_ version: String) -> some View {
            VStack(alignment: .leading, spacing: Space.small) {
                Text(L("Notes of version %1", version)).role(.heading).accessibilityAddTraits(.isHeader)
                if let notes = state.info?.notes {
                    if !Texts.isEnglish {
                        Text(L("This text comes from Bambu Lab in English.")).role(.small, .muted)
                    }
                    Text(verbatim: notes).role(.detail)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(L("The server has no notes of this version.")).role(.detail, .muted)
                }
            }
        }
    }
#endif
