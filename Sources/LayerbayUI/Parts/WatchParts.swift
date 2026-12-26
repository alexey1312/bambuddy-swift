import BambuddyAPI
import BambuddyCore
import LayerbayDesign
import SwiftUI

public extension WatchVerdict {
    /// One line that is true: the app does not call a print good when nobody looks at it.
    var word: String {
        switch self {
        case .safe: L("AI watches: the print looks good")
        case .warning: L("AI sees a possible problem")
        case .failure: L("AI sees a failed print")
        case .unknown: L("AI starts to watch")
        case .error: L("AI does not see the print now")
        }
    }

    var tone: PrinterStatus.Tone {
        switch self {
        case .failure: .danger
        case .warning, .error: .warning
        case .safe, .unknown: .calm
        }
    }
}

/// One line about the failure detection, for a card of a printer.
public struct WatchLine: View {
    let verdict: WatchVerdict

    public init(_ verdict: WatchVerdict) {
        self.verdict = verdict
    }

    public var body: some View {
        HStack(spacing: Space.tiny) {
            IconView(.eye)
            Text(verdict.word).multilineTextAlignment(.leading)
        }
        .role(.detail, verdict.tone.color)
    }
}

#if os(iOS) || os(macOS) || os(Android)
    /// The failure detection on the page of a printer. Only the person decides about the print.
    struct WatchSection: View {
        let printer: PrinterDetailStore
        let store: WatchStore

        var id: Int {
            printer.state.snapshot.id
        }

        var body: some View {
            if let verdict = store.state.verdict(id) {
                if store.state.hasAlarm(id) {
                    alarm(verdict)
                } else {
                    Button { printer.send(.openPanel(.watch)) } label: {
                        HStack(spacing: Space.medium) {
                            // The person already answered this alarm.
                            WatchLine(verdict)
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

        func alarm(_ verdict: WatchVerdict) -> some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                HStack(alignment: .top, spacing: Space.medium) {
                    IconView(.eye).role(.heading, verdict.tone.color)
                    VStack(alignment: .leading, spacing: Space.tiny) {
                        Text(verdict.word).role(.heading)
                        Text(L("Look at the camera. AI can make a mistake.")).role(.detail)
                    }
                }
                .spokenAsOne()
                AdaptiveRow(spacing: Space.medium) {
                    if printer.state.status.phase != .paused {
                        PillButton(title: L("Pause"), icon: .pause, isBusy: printer.state.command == .pause) {
                            printer.send(.pause)
                        }
                        .disabled(!printer.state.canSend(.pause))
                    }
                    PillButton(title: L("The print is good"), icon: .check, kind: .normal) {
                        store.send(.dismiss(id))
                    }
                }
            }
            .padding(Space.regular)
            .background(Color.app(verdict.tone.tint))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
        }
    }

    /// What the detection saw on this printer.
    struct WatchPanel: View {
        let printer: PrinterDetailStore
        let store: WatchStore

        var id: Int {
            printer.state.snapshot.id
        }

        var events: [WatchEvent] {
            store.state.events(of: id)
        }

        var body: some View {
            VStack(alignment: .leading, spacing: Space.large) {
                PanelTitle(
                    title: L("AI watches the print"),
                    detail: L("Your Bambuddy server looks at the camera and searches for a failed print."),
                )
                if let verdict = store.state.verdict(id) {
                    WatchLine(verdict)
                }
                if store.state.events == nil {
                    Text(L("Your account cannot read the earlier alarms.")).role(.detail, .muted)
                } else if events.isEmpty {
                    Text(L("No alarms since the last start of the server.")).role(.detail, .muted)
                } else {
                    VStack(alignment: .leading, spacing: Space.medium) {
                        Text(L("Earlier alarms")).role(.label)
                        ForEach(events) { event in
                            VStack(alignment: .leading, spacing: Space.hair) {
                                Text(event.verdict.word).role(.label, event.verdict.tone.color)
                                Text(Words.list(event.job, Words.moment(event.date))).role(.detail, .muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .spokenAsOne()
                        }
                    }
                }
            }
            .onAppear { store.send(.loadEvents) }
            if printer.state.status.checks != nil {
                PillButton(title: L("Checks of the printer"), icon: .layers, kind: .normal) {
                    printer.send(.openPanel(.checks))
                }
            }
        }
    }
#endif
