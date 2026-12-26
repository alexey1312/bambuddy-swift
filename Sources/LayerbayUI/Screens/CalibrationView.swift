#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension CalibrationPart {
        var word: String {
            switch self {
            case .bedLevel: L("Bed level")
            case .vibration: L("Vibration")
            case .motorNoise: L("Motor noise")
            case .nozzleOffset: L("Position of the two nozzles")
            case .hotBed: L("Level of the hot bed")
            }
        }

        var detail: String {
            switch self {
            case .bedLevel: L("The printer measures the plate for a good first layer.")
            case .vibration: L("The print head shakes to find its vibrations. This is loud.")
            case .motorNoise: L("The motors become quieter.")
            case .nozzleOffset: L("The parts of the two nozzles then fit together.")
            case .hotBed: L("The bed becomes very hot. Unload the filament from the nozzle first.")
            }
        }
    }

    extension CalibrationStep {
        var word: String {
            switch self {
            case .start: L("The printer moves to the start position")
            case .bedLevel: L("The printer measures the plate")
            case .vibration: L("The printer measures its vibrations")
            case .motorNoise: L("The printer makes its motors quieter")
            case .nozzleOffset: L("The printer measures its nozzles")
            case .hotBed: L("The printer measures the hot bed")
            case .heating: L("The printer heats")
            case .cooling: L("The printer cools")
            case .cleaning: L("The printer cleans the nozzle")
            }
        }
    }

    extension CalibrationObstacle {
        var word: String {
            switch self {
            case .offline: L("The printer is offline.")
            case .inUse: L("The printer is in use. Wait until it is ready.")
            case .plate: L("Confirm first that the plate is clear.")
            }
        }
    }

    /// What the printer does during a calibration, and what a person must know.
    struct CalibrationProgress: View {
        let step: CalibrationStep?

        var body: some View {
            HStack(alignment: .top, spacing: Space.medium) {
                ProgressView()
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(step?.word ?? L("The printer calibrates itself")).role(.heading)
                    Text(L("Do not touch the printer. You can stop the calibration on its display."))
                        .role(.detail, .muted)
                }
                Spacer(minLength: 0)
            }
            .padding(Space.regular)
            .background(Color.app(.tint))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
            .spokenAsOne()
        }
    }

    /// The calibration on the page of a printer, also when a person started it at a different place.
    struct CalibrationCard: View {
        let store: PrinterDetailStore

        var body: some View {
            if store.state.status.isCalibrating {
                CalibrationProgress(step: store.state.status.calibrationStep)
            }
        }
    }

    struct CalibrationPanel: View {
        let store: CalibrationStore

        var state: CalibrationState {
            store.state
        }

        var body: some View {
            PanelTitle(
                title: L("Calibration"),
                detail: L("The printer measures itself again. Do this after a move, a repair or a new firmware."),
            )
            if let error = state.error {
                Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
            }
            if state.isRunning {
                CalibrationProgress(step: state.status.calibrationStep)
            } else if state.isAsking {
                question
            } else {
                choice
            }
        }

        @ViewBuilder var choice: some View {
            if state.hasEnded {
                HStack(spacing: Space.small) {
                    IconView(.check)
                    Text(L("The calibration ended."))
                }
                .role(.label, .accent)
                .spokenAsOne()
            }
            VStack(alignment: .leading, spacing: Space.small) {
                ForEach(state.parts) { part in
                    ChoiceRow(title: part.word, detail: part.detail, isSelected: state.selection.contains(part)) {
                        store.send(.toggle(part))
                    }
                }
            }
            .disabled(state.isStarting)
            if let obstacle = state.obstacle {
                Text(obstacle.word).role(.detail, .warning)
            }
            PillButton(title: L("Start the calibration"), isBusy: state.isStarting) { store.send(.request) }
                .disabled(!state.canStart)
        }

        var question: some View {
            VStack(alignment: .leading, spacing: Space.medium) {
                Text(L("Is the plate empty?")).role(.heading)
                Text(L("The printer moves and becomes hot. A print or a tool on the plate can damage it."))
                    .role(.detail)
                PillButton(title: L("The plate is empty, start"), icon: .check) { store.send(.confirm) }
                PillButton(title: L("Cancel"), kind: .normal) { store.send(.cancel) }
            }
            .padding(Space.regular)
            .background(Color.app(.warningTint))
            .clipShape(RoundedRectangle(cornerRadius: Radius.large))
        }
    }
#endif
