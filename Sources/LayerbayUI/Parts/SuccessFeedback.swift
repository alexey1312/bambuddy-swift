#if os(iOS) || os(macOS) || os(Android)
    import BambuddyCore
    import SwiftUI

    /// A tap in the hand when an action of the user succeeded: the server or the printer confirmed it.
    ///
    /// It is one invisible view, so a panel that closes after its action does not lose the tap.
    struct SuccessFeedback: View {
        let main: MainModel

        var count: Int {
            // The state of the list tells when a different printer opens.
            let isOpen = Store.of(main.printers).state.opened != nil
            let printer = isOpen ? main.printers.detail.map {
                Store.of($0).state.successes + Store.of($0.care).state.successes
            } ?? 0 : 0
            return printer + Store.of(main.queue).state.successes + Store.of(main.library).state.successes
                + Store.of(main.archive).state.successes + Store.of(main.filament).state.successes
                + Store.of(main.stock).state.successes + Store.of(main.virtualPrinters).state.successes
                + Store.of(main.importer).state.successes + Store.of(main.slots).state.successes
                + Store.of(main.upload).state.successes + Store.of(main.projects).state.successes
                + Store.of(main.printProject).state.successes + Store.of(main.projectTransfer).state.successes
                + Store.of(main.scan).state.successes
        }

        var body: some View {
            Color.clear.frame(width: 0, height: 0)
                // A printer that closes makes the number smaller. This is no success.
                .sensoryFeedback(.success, trigger: count) { $0 < $1 }
                .accessibilityHidden(true)
        }
    }
#endif
