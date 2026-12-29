import AppIntents
import BambuddyCore
import LayerbayWidget
import SwiftUI

// Siri AI can select these actions for a request in free words. This is a developer preview of Apple:
// it works for a build from Xcode and for internal testers, and other people get the usual actions.
// "Stop" and the temperatures are not here on purpose: a wrong guess destroys a print.

@available(iOS 27.3, macOS 27.3, *)
extension PrintReportIntent: ToolIntent {}
@available(iOS 27.3, macOS 27.3, *)
extension PausePrintIntent: ToolIntent {}
@available(iOS 27.3, macOS 27.3, *)
extension ResumePrintIntent: ToolIntent {}
@available(iOS 27.3, macOS 27.3, *)
extension SetLightIntent: ToolIntent {}
@available(iOS 27.3, macOS 27.3, *)
extension QueueModelIntent: ToolIntent {}
@available(iOS 27.3, macOS 27.3, *)
extension FilamentLeftIntent: ToolIntent {}
@available(iOS 27.3, macOS 27.3, *)
extension FindPrintsIntent: ToolIntent {}

#if os(iOS)
    @available(iOS 27.3, *)
    extension OpenPrinterIntent: ToolIntent {}
    @available(iOS 27.3, *)
    extension OpenModelIntent: ToolIntent {}
    @available(iOS 27.3, *)
    extension OpenScreenIntent: ToolIntent {}
#endif

/// Siri AI shows this card in place of the name of the printer.
@available(iOS 27.3, macOS 27.3, *)
extension PrinterEntity: SnippetRepresentableEntity {
    static var snippet: some EntitySnippetContent<Self> {
        CardSnippet(supportedFamilies: [.standard]) { printer, _ in
            PrinterCards([printer.snapshot], language: IntentHost.services.preferences.loadLanguage())
        }
    }
}
