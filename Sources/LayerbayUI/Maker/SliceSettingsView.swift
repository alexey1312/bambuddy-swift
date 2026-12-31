#if os(iOS) || os(macOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The settings that a person changes most often. A changed one has a different color and the way back.
    struct SliceSettingsView: View {
        let form: SliceForm
        let store: ImportStore

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                if form.hasFileSettings {
                    SwitchRow(
                        name: L("Use the settings of the file"),
                        detail: settingsDetail, isOn: form.usesFileSettings,
                    ) { store.send(.setFileSettings($0)) }
                        .disabled(!form.permitsFileSettings)
                }
                if form.canChangeSettings {
                    ForEach(SliceSetting.allCases) { setting in
                        if setting != .layerHeight || form.hasFileSettings {
                            Divider()
                        }
                        if setting == .supports {
                            supports
                        } else {
                            NumberSettingRow(setting: setting, form: form, store: store)
                        }
                    }
                }
            }
            .slotBox()
        }

        /// With these settings, the server ignores the selected profiles. The person must know when that is wrong.
        var settingsDetail: String? {
            switch form.fitsFile {
            case true?:
                form.usesFileSettings
                    ? L("The author made them for this printer. Turn them off to change a setting.") : nil
            case false?: L("The file is for a different printer or nozzle, so the selected profiles apply.")
            case nil: L("Only for a file for this printer and nozzle. The selected profiles then do not apply.")
            }
        }

        @ViewBuilder var supports: some View {
            let shown = form.shownSettings.supports
            MenuRow(
                name: L("Supports"), selected: shown?.rawValue ?? "",
                options: (shown == nil ? [MenuOption(id: "", name: L("As in the profile"))] : [])
                    + SliceSettings.Supports.allCases.map { MenuOption(id: $0.rawValue, name: $0.word) },
            ) { id in
                if let supports = SliceSettings.Supports(rawValue: id) {
                    store.send(.setSupports(supports))
                }
            }
            if let shown, shown != .none {
                SwitchRow(
                    name: L("Only from the plate"), detail: L("No support stands on the model."),
                    isOn: form.shownSettings.onlyFromPlate ?? false,
                ) { store.send(.setOnlyFromPlate($0)) }
            }
            if form.isChanged(.supports) {
                SettingReset(
                    text: form.baseSettings.supports?.word, setting: .supports, store: store,
                )
            }
        }
    }

    /// A number between two buttons.
    struct NumberSettingRow: View {
        let setting: SliceSetting
        let form: SliceForm
        let store: ImportStore

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                AdaptiveRow(spacing: Space.small) {
                    Text(setting.word).role(form.isChanged(setting) ? .label : .detail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityHidden(true)
                    if form.isAvailable(setting) {
                        HStack(spacing: Space.tiny) {
                            step(.minus, L("Less: %1", setting.word), -1)
                            Text(value).role(.label, form.isChanged(setting) ? .accent : .text)
                                .steadyDigits().multilineTextAlignment(.center).frame(minWidth: 72)
                                .accessibilityLabel(Text(Words.list(setting.word, value)))
                            step(.plus, L("More: %1", setting.word), 1)
                        }
                    } else {
                        Text(form.isReadingValues ? L("Loading…") : L("As in the profile")).role(.detail, .muted)
                            .multilineTextAlignment(.trailing)
                            .frame(minHeight: Target.height)
                            .accessibilityLabel(Text(Words.list(setting.word, L("As in the profile"))))
                    }
                }
                if form.isChanged(setting) {
                    SettingReset(
                        text: form.value(setting, of: form.baseSettings).map(setting.text), setting: setting,
                        store: store,
                    )
                }
            }
        }

        var value: String {
            form.value(setting, of: form.shownSettings).map(setting.text)
                ?? (form.isReadingValues ? "…" : L("As in the profile"))
        }

        func step(_ icon: Icon, _ name: String, _ count: Int) -> some View {
            let next = form.next(setting, count)
            return RoundButton(icon, name) {
                if let next {
                    store.send(.setSetting(setting, next))
                }
            }
            #if os(iOS) || os(macOS)
            .buttonRepeatBehavior(.enabled)
            #endif
            .disabled(next == nil)
            .opacity(next == nil ? 0.4 : 1)
        }
    }

    /// Goes back to the value of the profile, and names it.
    struct SettingReset: View {
        let text: String?
        let setting: SliceSetting
        let store: ImportStore

        var body: some View {
            Button { store.send(.resetSetting(setting)) } label: {
                Text(text.map { L("Back to the profile: %1", $0) } ?? L("Back to the profile")).role(.small, .accent)
                    .frame(minHeight: 32)
                    .wholeArea()
            }
            .pressable()
            .accessibilityLabel(Text(Words.list(setting.word, text.map { L("Back to the profile: %1", $0) })))
        }
    }

    extension SliceSetting {
        var word: String {
            switch self {
            case .layerHeight: L("Layer height")
            case .walls: L("Walls")
            case .infill: L("Infill")
            case .supports: L("Supports")
            case .speed: L("Speed")
            }
        }

        func text(_ value: Double) -> String {
            switch self {
            case .layerHeight: L("%1 mm", Words.number(value))
            case .walls: String(Int(value))
            case .infill, .speed: "\(Int(value))\u{00A0}%"
            case .supports: ""
            }
        }
    }

    extension SliceSettings.Supports {
        var word: String {
            switch self {
            case .none: L("No supports")
            case .tree: L("Tree supports")
            case .normal: L("Normal supports")
            }
        }
    }
#endif
