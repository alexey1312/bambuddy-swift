import AppIntents

/// The sentences for Siri. They work without a set-up. Siri has no Kazakh.
struct LayerbayShortcuts: AppShortcutsProvider {
    static let shortcutTileColor = ShortcutTileColor.teal

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PrintReportIntent(),
            phrases: [
                "How is my print in \(.applicationName)",
                "Print progress in \(.applicationName)",
                "When is my print ready in \(.applicationName)",
            ],
            shortTitle: "Print progress", systemImageName: "printer.fill",
        )
        AppShortcut(
            intent: PausePrintIntent(),
            phrases: ["Pause the print in \(.applicationName)", "Pause \(.applicationName)"],
            shortTitle: "Pause the print", systemImageName: "pause.fill",
        )
        AppShortcut(
            intent: ResumePrintIntent(),
            phrases: ["Continue the print in \(.applicationName)", "Resume \(.applicationName)"],
            shortTitle: "Continue the print", systemImageName: "play.fill",
        )
        AppShortcut(
            intent: SetLightIntent(),
            phrases: ["Switch the light in \(.applicationName)", "Printer light in \(.applicationName)"],
            shortTitle: "Switch the light", systemImageName: "lightbulb",
        )
        #if os(iOS)
            AppShortcut(
                intent: OpenScreenIntent(),
                phrases: ["Open the \(\.$target) in \(.applicationName)"],
                shortTitle: "Open a screen", systemImageName: "list.bullet",
            )
        #endif
    }
}
