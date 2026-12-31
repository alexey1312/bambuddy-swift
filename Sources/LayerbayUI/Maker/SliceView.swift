#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The profiles for a slice. The way back is at the top, and the one main button stays visible.
    struct SliceView: View {
        let form: SliceForm
        let store: ImportStore
        let images: ImageLibrary

        var body: some View {
            VStack(spacing: 0) {
                SheetBar(title: L("Slice"), detail: store.state.file?.name, icon: .back, name: L("Back")) {
                    store.send(.cancelSlice)
                }
                ScrollView {
                    VStack(spacing: Space.medium) {
                        if let error = store.state.error {
                            Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                        }
                        if let file = store.state.file {
                            PrintPicture(.file(file.id), images: images, size: 144)
                                .frame(maxWidth: .infinity).slotBox()
                        }
                        if form.presets == nil {
                            ProgressView().frame(maxWidth: .infinity).padding(Space.large)
                        } else {
                            profiles
                            colors
                            SwitchRow(
                                name: L("Use the settings of the file"),
                                detail: settingsDetail, isOn: form.usesFileSettings,
                            ) { store.send(.setFileSettings($0)) }
                                .disabled(!form.permitsFileSettings)
                                .slotBox()
                        }
                    }
                    .padding(.horizontal, Space.regular)
                    .padding(.vertical, Space.small)
                    .readable(520)
                }
                Divider()
                PillButton(title: L("Slice"), icon: .slice) { store.send(.confirmSlice) }
                    .disabled(!form.canSlice)
                    .padding(.horizontal, Space.regular)
                    .padding(.vertical, Space.medium)
                    .readable(520)
            }
        }

        /// With these settings, the server ignores the selected profiles. The person must know when that is wrong.
        var settingsDetail: String {
            switch form.fitsFile {
            case true?: L("The author made them for this printer. The selected profiles do not apply.")
            case false?: L("The file is for a different printer or nozzle, so the selected profiles apply.")
            case nil: L("Only for a file for this printer and nozzle. The selected profiles then do not apply.")
            }
        }

        var profiles: some View {
            VStack(spacing: Space.small) {
                if form.plates.count > 1 {
                    MenuRow(
                        name: L("Plate"), selected: String(form.plate),
                        options: form.plates.map {
                            MenuOption(id: String($0.id), name: Words.list(String($0.id), $0.name))
                        },
                    ) { id in
                        if let plate = Int(id) {
                            store.send(.selectSlicePlate(plate))
                        }
                    }
                    Divider()
                }
                MenuRow(name: L("Printer"), selected: form.printer?.id ?? "", options: options(.printer)) {
                    store.send(.selectPreset(.printer, $0))
                }
                Divider()
                MenuRow(name: L("Process"), selected: form.process?.id ?? "", options: options(.process)) {
                    store.send(.selectPreset(.process, $0))
                }
            }
            .slotBox()
        }

        @ViewBuilder var colors: some View {
            if form.isReadingColors {
                HStack(spacing: Space.small) {
                    ProgressView()
                    Text(L("The server reads the colors of the file…")).role(.detail, .muted)
                }
                .slotBox()
            } else {
                VStack(spacing: Space.small) {
                    ForEach(form.usedColors) { color in
                        if color.id != form.usedColors.first?.id {
                            Divider()
                        }
                        HStack(spacing: Space.small) {
                            if color.color != nil {
                                Swatch(color: color.color)
                            }
                            MenuRow(
                                name: color.color == nil
                                    ? L("Filament") : "\(color.id) · \(ColorChoice.nearest(color.color))",
                                detail: color.material, selected: form.filaments[color.id]?.id ?? "",
                                options: (form.filaments[color.id] == nil
                                    ? [MenuOption(id: "", name: L("Select a profile"))] : []) + options(.filament),
                            ) { store.send(.selectFilament(color: color.id, id: $0)) }
                        }
                    }
                }
                .slotBox()
            }
        }

        func options(_ kind: ImportState.PresetKind) -> [MenuOption] {
            form.options(kind).map { MenuOption(id: $0.id, name: $0.name) }
        }
    }
#endif
