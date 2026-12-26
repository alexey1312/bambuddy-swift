import BambuddyAPI
import Foundation

extension FilamentUnit {
    /// The letter on the display of the printer.
    var letter: String {
        let index = id >= 128 ? id - 128 : id
        let letter = index < 26 ? String(UnicodeScalar(UInt8(65 + index))) : String(id)
        return isHighTemperature ? "HT-" + letter : letter
    }

    var title: String {
        rack?.rawValue ?? L("AMS %1", letter)
    }

    func slotName(_ index: Int) -> String {
        rack == nil ? letter + String(index + 1) : "H" + String(index + 1)
    }
}

extension PrinterStatus {
    func name(of slot: Int) -> String {
        for unit in units {
            if let index = unit.slots.firstIndex(where: { $0.id == slot }) {
                return unit.slotName(index)
            }
        }
        guard external.count > 1, let index = external.firstIndex(where: { $0.id == slot }) else {
            return L("External")
        }
        return L("External") + " " + String(index + 1)
    }
}

extension PrinterStatus {
    /// What a person does now. nil for a problem that the app does not know.
    func step(for problem: PrinterProblem) -> String? {
        let button = problem.answers.first { $0.group == .resume }?.title ?? L("Resume")
        return step(for: problem, button)
    }

    private func step(for problem: PrinterProblem, _ button: String) -> String? {
        switch problem.emptyPlace {
        case .external: L("Put new filament in the external holder. Then tap “%1”.", button)
        case let .slot(id):
            if let slot = slot(id), let filament = slot.name ?? slot.material, !filament.isEmpty {
                L("Put %1 in slot %2. Then tap “%3”.", filament, name(of: id), button)
            } else {
                L("Put new filament in slot %1. Then tap “%2”.", name(of: id), button)
            }
        case nil: nil
        }
    }

    /// One line for a list, the watch and the TV, in the language of the app when the app knows the problem.
    public func line(for problem: PrinterProblem) -> String {
        switch problem.emptyPlace {
        case .external: L("The filament ended: %1", L("External"))
        case let .slot(id): L("The filament ended: %1", name(of: id))
        case nil: problem.message
        }
    }
}

extension ProblemAnswer {
    var title: String {
        switch group {
        case .resume: L("Problem solved, continue")
        case .resumeWithDefect: L("Continue with the defect")
        case .ignore: L("Ignore and continue")
        case .stop: L("Stop the print")
        case .retry: L("Try again")
        case .done: L("Done")
        case .abort: L("End the filament change")
        case .confirm: L("OK")
        case .readNozzle: L("Read the nozzle again")
        case .stopDrying: L("Stop drying")
        case .stopPurification: L("Switch off the air filter")
        case .silenceAlarm: L("Switch off the sound")
        case .camera: L("Look at the camera")
        }
    }

    var question: String {
        switch group {
        case .stop: L("Stop this print?")
        case .ignore: L("Ignore this problem?")
        case .resumeWithDefect: L("Continue a print with a defect?")
        case .abort: L("End the change of the filament?")
        default: L("Switch off the sound of the alarm?")
        }
    }

    var warning: String {
        switch group {
        case .stop: L("You cannot continue a print after a stop.")
        case .ignore: L("The printer continues and does not check this problem again. The print can fail.")
        case .resumeWithDefect: L("The defect stays in the print.")
        case .abort: L("The printer stops the filament change. Then look at the printer.")
        default: L("Look at the printer first. This only ends the sound.")
        }
    }

    var kind: PillButton.Kind {
        switch group {
        case .resume: .primary
        case .stop, .abort: .danger
        default: .normal
        }
    }
}
