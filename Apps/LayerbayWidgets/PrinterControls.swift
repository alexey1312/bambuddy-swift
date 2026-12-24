#if os(iOS)
    import AppIntents
    import BambuddyCore
    import SwiftUI
    import WidgetKit

    /// The printer that a person selects for a control.
    struct PrinterChoice: ControlConfigurationIntent {
        static let title: LocalizedStringResource = "Printer"

        @Parameter(title: "Printer") var printer: PrinterEntity?
    }

    struct LightProvider: AppIntentControlValueProvider {
        struct Value {
            var isOn: Bool
            var printer: PrinterEntity?
        }

        func previewValue(configuration: PrinterChoice) -> Value {
            Value(isOn: true, printer: configuration.printer)
        }

        func currentValue(configuration: PrinterChoice) async throws -> Value {
            let printers = try? await PrinterRemote.printers(configuration.printer?.id, IntentHost.services).get()
            return Value(
                isOn: (printers ?? []).contains { $0.status.isLightOn == true }, printer: configuration.printer,
            )
        }
    }

    struct LightControl: ControlWidget {
        var body: some ControlWidgetConfiguration {
            AppIntentControlConfiguration(
                kind: "dev.proteinunit.layerbay.light", provider: LightProvider(),
            ) { value in
                ControlWidgetToggle(
                    "Printer light", isOn: value.isOn, action: SetLightIntent(printer: value.printer),
                ) { isOn in
                    Label(isOn ? "On" : "Off", systemImage: isOn ? "lightbulb.fill" : "lightbulb")
                }
                .tint(.yellow)
            }
            .displayName("Printer light")
            .description("Switches the light of a printer.")
        }
    }

    struct PauseControl: ControlWidget {
        var body: some ControlWidgetConfiguration {
            AppIntentControlConfiguration(
                kind: "dev.proteinunit.layerbay.pause", intent: PrinterChoice.self,
            ) { choice in
                ControlWidgetButton(action: PausePrintIntent(printer: choice.printer)) {
                    Label("Pause the print", systemImage: "pause.fill")
                }
            }
            .displayName("Pause the print")
            .description("Pauses the print. The phone must be unlocked.")
        }
    }
#endif
