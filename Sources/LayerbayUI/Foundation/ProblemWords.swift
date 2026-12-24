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
        return L("External")
    }
}

extension PrinterStatus {
    /// What a person does now. nil for a problem that the app does not know.
    func step(for problem: PrinterProblem) -> String? {
        switch problem.emptyPlace {
        case .external: L("Put new filament in the external holder. Then tap “%1”.", L("Resume"))
        case let .slot(id):
            if let slot = slot(id), let filament = slot.name ?? slot.material, !filament.isEmpty {
                L("Put %1 in slot %2. Then tap “%3”.", filament, name(of: id), L("Resume"))
            } else {
                L("Put new filament in slot %1. Then tap “%2”.", name(of: id), L("Resume"))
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
