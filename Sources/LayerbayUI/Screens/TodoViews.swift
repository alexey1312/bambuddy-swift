#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension TodoEntry {
        var title: String {
            switch kind {
            case .clearPlate: L("Clear the plate")
            case .refillPlates: L("Put in clean plates")
            case .insertCard: L("Insert the memory card")
            case .loadFilament where filaments.contains(where: \.isShort): L("Change the spool")
            case .loadFilament: L("Load the filament")
            case .start: L("Start the print")
            case .sensor: L("A sensor stops the start")
            case .power: L("The printer did not switch on")
            case .lastPrintFailed: L("Check the last print")
            case .missingFile: L("A file is missing")
            }
        }

        /// Why the prints wait. The filament has its own lines.
        var cause: String? {
            switch kind {
            case .clearPlate: L("The last print is still on the plate.")
            case .refillPlates: L("The plate changer is empty.")
            case .insertCard: L("The printer has no card for the files.")
            case .loadFilament, .start: nil
            case .sensor: detail
            case .power: L("The plug is on, but the printer does not answer.")
            case .lastPrintFailed where printers.isEmpty: L("It failed, so the queue stopped.")
            case .lastPrintFailed: L("It failed, so the queue stopped: %1.", printers.joined(separator: ", "))
            case .missingFile:
                L("“%1” is in the trash of the server. Restore it in Bambuddy.", detail ?? jobs.first?.name ?? "")
            }
        }

        var icon: Icon {
            switch kind {
            case .clearPlate, .refillPlates: .plate
            case .insertCard: .save
            case .loadFilament: .filament
            case .start: .play
            case .sensor: .lock
            case .power: .power
            case .lastPrintFailed, .missingFile: .warning
            }
        }

        var tone: PrinterStatus.Tone {
            switch kind {
            case .start: .active
            case .power, .lastPrintFailed, .missingFile: .danger
            default: .warning
            }
        }

        /// The prints that wait: one name, or a number.
        var waiting: String? {
            if kind == .missingFile { return nil }
            guard let first = jobs.first else { return nil }
            if kind == .start {
                return jobs.count == 1 ? first.name : L("%1 and %2 more", first.name, String(jobs.count - 1))
            }
            return jobs.count == 1 ? L("“%1” waits for it.", first.name) : L("Prints that wait: %1", String(jobs.count))
        }
    }

    extension TodoTask {
        var word: String {
            switch self {
            case .clearPlate: L("The plate is clear")
            case .refillPlates: L("The plates are in")
            case .resume, .resumeModel: L("Continue the queue")
            }
        }
    }

    /// What the waiting prints need from a person. The groups are printers: a person walks to a printer.
    struct TodoList: View {
        let main: MainModel

        var state: QueueState {
            Store.of(main.queue).state
        }

        var body: some View {
            let store = Store.of(main.queue)
            VStack(alignment: .leading, spacing: Space.regular) {
                HStack {
                    Text(L("What to do now")).role(.heading).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Space.small)
                    Text(String(state.taskCount)).role(.label, .muted).steadyDigits()
                }
                .spokenAsOne()
                cellGrid(state.todo, minimum: 340, spacing: Space.regular) { group in
                    VStack(alignment: .leading, spacing: Space.medium) {
                        HStack(spacing: Space.small) {
                            IconView(group.printer == nil ? .layers : .printers).role(.label, .muted)
                            Text(group.printer == nil ? L("Any %1", group.name) : group.name).role(.label).lines(1)
                        }
                        .spokenAsOne()
                        .accessibilityAddTraits(.isHeader)
                        // A printer can have two entries of one kind, for example for two filaments.
                        ForEach(Array(group.entries.enumerated()), id: \.offset) { _, entry in
                            Divider()
                            TodoRow(group: group, entry: entry, main: main)
                        }
                    }
                    .card(padding: Space.regular)
                }
            }
            .confirmationDialog(
                taskQuestion, isPresented: question(state.task != nil) { store.send(.cancelTask) },
                titleVisibility: .visible,
            ) {
                Button(state.task?.word ?? "") { store.send(.confirmTask) }
                Button(L("Cancel"), role: .cancel) { store.send(.cancelTask) }
            } message: {
                Text(L("The next print can start immediately. An old print on the plate can damage the printer."))
            }
        }

        var taskQuestion: String {
            let group = state.todo.first { group in group.entries.contains { TodoTask($0, in: group) == state.task } }
            return switch state.task {
            case .refillPlates: L("Are clean plates in %1?", group?.name ?? "")
            case .resumeModel: L("Are the plates of all %1 clear?", group?.name ?? "")
            default: L("Is the plate of %1 clear?", group?.name ?? "")
            }
        }
    }

    struct TodoRow: View {
        let group: TodoGroup
        let entry: TodoEntry
        let main: MainModel

        var state: QueueState {
            Store.of(main.queue).state
        }

        var body: some View {
            HStack(alignment: .top, spacing: Space.medium) {
                IconView(entry.icon).role(.label, entry.tone.color)
                    .frame(width: 24, height: 24)
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(entry.title).role(.label)
                    if let cause = entry.cause {
                        Text(cause).role(.detail, .muted)
                    }
                    ForEach(Array(entry.filaments.enumerated()), id: \.offset) { _, filament in
                        TodoFilament(filament: filament, printer: group.printer, slots: Store.of(main.slots).state)
                    }
                    if let waiting = entry.waiting {
                        Text(waiting).role(.detail, .muted)
                    }
                    button
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        @ViewBuilder var button: some View {
            if let task = TodoTask(entry, in: group) {
                action(task.word, isBusy: state.busyTask == task) { Store.of(main.queue).send(.requestTask(task)) }
                    .disabled(state.busyTask != nil)
            } else if entry.kind == .start, let job = entry.jobs.first(where: \.canStart) {
                action(L("Start “%1”", job.name), isBusy: state.busyItem == job.id) {
                    Store.of(main.queue).send(.requestStart(job.id))
                }
                .disabled(state.busyItem != nil)
            } else if entry.kind == .loadFilament {
                action(L("Open the filament")) { Store.of(main).send(.selectSection(.filament)) }
            } else if entry.kind == .power, let printer = group.printer {
                action(L("Open the printer")) {
                    Store.of(main).send(.selectSection(.printers))
                    Store.of(main.printers).send(.openPrinter(printer))
                }
            }
        }

        func action(_ title: String, isBusy: Bool = false, _ onTap: @escaping () -> Void) -> some View {
            Button(action: onTap) {
                HStack(spacing: Space.small) {
                    if isBusy {
                        ProgressView()
                    }
                    Text(title).role(.label, .accent).multilineTextAlignment(.leading)
                }
                // Without the whole row, a rounding error of the width divides a short text.
                .frame(maxWidth: .infinity, minHeight: Target.height, alignment: .leading)
                .wholeArea()
            }
            .pressable()
        }
    }

    /// The material and the color in words, next to the color: similar colors need a name.
    struct TodoFilament: View {
        let filament: TodoEntry.Filament
        let printer: Int?
        let slots: SlotState

        var name: String {
            Words.list(filament.material, filament.colorName ?? filament.color.map { ColorChoice.nearest($0) })
        }

        var note: String? {
            if filament.isShort {
                let slot = filament.slots.first
                guard let slot, let left = slot.remainingGrams, let needed = filament.neededGrams else {
                    return L("The spool has too little for the print.")
                }
                return L(
                    "%1 has %2, and the print needs %3.", place(slot) ?? L("The spool"), Words.grams(left),
                    Words.grams(needed),
                )
            }
            return filament.isOutOfStock ? L("Not in stock") : nil
        }

        func place(_ slot: TodoEntry.Slot) -> String? {
            guard let printer,
                  let status = slots.printers.first(where: { $0.id == printer })?.status else { return nil }
            return status.slot(at: SlotPlace(printer: printer, unit: slot.unit, slot: slot.slot))
                .map { status.name(of: $0.id) }
        }

        var body: some View {
            HStack(spacing: Space.small) {
                Swatch(color: filament.color)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).role(.detail)
                    if let note {
                        Text(note).role(.small, .muted)
                    }
                }
            }
            .spokenAsOne()
        }
    }
#endif
