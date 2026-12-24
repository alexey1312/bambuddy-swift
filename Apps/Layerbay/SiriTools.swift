import AppIntents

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
