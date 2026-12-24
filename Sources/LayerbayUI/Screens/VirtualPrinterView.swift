#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension TrayItem {
        var picture: ImageLibrary.Picture? {
            archiveID.map { .archive($0) } ?? fileID.map { .file($0) }
        }

        var binItem: BinItem {
            BinItem(id: id, picture: picture, bulk: min(Double(bytes ?? 0) / 8_000_000, 1))
        }
    }

    /// The virtual printers after the real ones. Each has a tray and not a camera: it receives files.
    struct VirtualPrinterList: View {
        let store: VirtualPrinterStore
        let images: ImageLibrary

        var body: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                Text(L("Virtual printer")).role(.label, .muted).accessibilityAddTraits(.isHeader)
                    .padding(.top, Space.small)
                ForEach(store.state.content.printers) { printer in
                    Button { store.send(.open(printer.id)) } label: {
                        VirtualPrinterCard(printer: printer, items: store.state.items(of: printer), images: images)
                    }
                    .pressable()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    struct VirtualPrinterCard: View {
        let printer: VirtualPrinter
        let items: [TrayItem]
        let images: ImageLibrary

        var body: some View {
            VStack(alignment: .leading, spacing: Space.regular) {
                HStack(alignment: .top, spacing: Space.small) {
                    VStack(alignment: .leading, spacing: Space.tiny) {
                        Text(printer.name).role(.heading).lineLimit(1)
                        StatusLabel(word: printer.word, tone: printer.tone)
                    }
                    Spacer(minLength: Space.small)
                    if !items.isEmpty {
                        Text(String(items.count)).role(.value).rollingDigits(items.count)
                            .accessibilityLabel(Text(L("Files: %1", String(items.count))))
                    }
                    IconView(.chevron).role(.small, .muted).padding(.top, Space.tiny)
                }
                if printer.mode != .proxy {
                    Bin(items: items.map(\.binItem), images: images, size: 92)
                        .opacity(printer.isEnabled ? 1 : 0.5)
                }
                Text(printer.explanation).role(.detail, .muted).multilineTextAlignment(.leading)
            }
            .card()
            .spokenAsOne()
        }
    }

    /// The files that wait for a decision.
    struct VirtualPrinterView: View {
        let store: VirtualPrinterStore
        let images: ImageLibrary
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        var state: VirtualPrinterState {
            store.state
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    if let printer = state.openedPrinter {
                        content(printer)
                    }
                    PillButton(title: L("Close"), kind: .normal) { store.send(.close) }
                }
                .padding(Space.huge)
                .readable(520)
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 480, height: 620)
            #endif
                .confirmationDialog(
                    L("Discard “%1”?", state.discardUpload?.title ?? ""), isPresented: Binding(
                        get: { state.discard != nil }, set: { if !$0 { store.send(.cancelDiscard) } },
                    ), titleVisibility: .visible,
                ) {
                    Button(L("Discard"), role: .destructive) { store.send(.confirmDiscard) }
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelDiscard) }
                } message: {
                    Text(L("The server deletes this file. You can send it again from the slicer."))
                }
        }

        @ViewBuilder func content(_ printer: VirtualPrinter) -> some View {
            let items = state.items(of: printer)
            VStack(alignment: .leading, spacing: Space.tiny) {
                Text(printer.name).role(.screen).accessibilityAddTraits(.isHeader)
                StatusLabel(word: printer.word, tone: printer.tone)
                Text(printer.explanation).role(.detail, .muted)
            }
            if let error = state.error {
                Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
            }
            if let name = state.accepted {
                Banner(text: L("“%1” is in your library.", name), tone: .active)
            }
            if printer.mode == .review {
                Bin(items: items.map(\.binItem), images: images, size: 120)
                if items.isEmpty {
                    Text(L("The tray is empty. Send a file from the slicer to this printer."))
                        .role(.body, .muted)
                }
                VStack(spacing: Space.medium) {
                    ForEach(items) { item in
                        row(item)
                    }
                }
                .animation(reduceMotion ? nil : .snappy(duration: Motion.roll), value: items)
            }
        }

        func row(_ item: TrayItem) -> some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                VStack(alignment: .leading, spacing: Space.hair) {
                    Text(item.name).role(.label).lineLimit(2)
                    Text(Words.list(item.date.map(Words.moment), item.bytes.map(Words.size))).role(.detail, .muted)
                }
                HStack(spacing: Space.small) {
                    PillButton(
                        title: L("Accept"), icon: .check, isBusy: state.busyUpload == item.uploadID,
                    ) { item.uploadID.map { store.send(.accept($0)) } }
                    PillButton(title: L("Discard"), kind: .normal) {
                        item.uploadID.map { store.send(.requestDiscard($0)) }
                    }
                }
                .disabled(state.busyUpload != nil)
            }
            .padding(Space.regular)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.app(.group))
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        }
    }
#endif
