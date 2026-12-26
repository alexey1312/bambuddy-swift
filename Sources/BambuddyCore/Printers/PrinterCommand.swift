import BambuddyAPI
import ReflexKit

/// A movement of the printer without a print.
public enum PrinterMove: Codable, Equatable, Sendable {
    /// The printer moves to its start position in a safe order.
    case start
    case right(Int), left(Int), back(Int), front(Int)
    /// The distance between the nozzle and the bed.
    case open(Int), close(Int)

    public static let steps = [1, 10, 30]

    var distance: Int {
        switch self {
        case .start: 0
        case let .right(step), let .left(step), let .back(step), let .front(step), let .open(step),
             let .close(step): step
        }
    }

    func perform(_ client: BambuddyClient, printer: Int) async throws {
        switch self {
        case .start: try await client.goToStart(printer)
        case let .right(step): try await client.move(x: Double(step), y: 0, printer: printer)
        case let .left(step): try await client.move(x: -Double(step), y: 0, printer: printer)
        case let .back(step): try await client.move(x: 0, y: Double(step), printer: printer)
        case let .front(step): try await client.move(x: 0, y: -Double(step), printer: printer)
        case let .open(step): try await client.changeGap(Double(step), printer: printer)
        case let .close(step): try await client.changeGap(-Double(step), printer: printer)
        }
    }
}

public enum Heater: String, Codable, Sendable, CaseIterable, Identifiable {
    case nozzle, secondNozzle, bed, chamber

    public var id: String {
        rawValue
    }

    /// The highest temperature that the app sets.
    public var limit: Int {
        switch self {
        case .nozzle, .secondNozzle: 300
        case .bed: 110
        case .chamber: 65
        }
    }

    public func value(in status: PrinterStatus) -> Temperature? {
        switch self {
        case .nozzle: status.nozzle
        case .secondNozzle: status.secondNozzle
        case .bed: status.bed
        case .chamber: status.chamber
        }
    }
}

/// A command that the printer does some time after the server accepts it.
public enum PrinterCommand: Codable, Equatable, Sendable {
    case pause, resume, stop
    case light(Bool)
    case speed(PrintSpeed)
    case heat(Heater, Int)
    case fan(Fan, Int)
    case load(Int), unload(Int)
    case dry(unit: Int, temperature: Int, hours: Int), stopDrying(Int)
    case skip([Int])
    case move(PrinterMove)
    case clearPlate
    case clearProblems
    case answer(ProblemReply)
    case check(PrintCheck, Bool, CheckSensitivity)

    /// A person must not wait for the answer to a different command to pause or stop a print.
    func replaces(_ current: PrinterCommand) -> Bool {
        switch (self, current) {
        // The app reads the objects again after a skip, and this takes less than a second.
        case (.stop, .stop), (.pause, .pause), (.pause, .resume), (.pause, .stop), (.pause, .skip): false
        case (.stop, _), (.pause, _): true
        default: false
        }
    }

    /// The status shows the wish of the person first, so only a later one confirms it.
    var isCheck: Bool {
        if case .check = self { true } else { false }
    }

    var isMove: Bool {
        if case .move = self { true } else { false }
    }

    /// The status never shows the result, so the command ends when the server accepts it.
    var hasNoResult: Bool {
        switch self {
        case .skip, .move: true
        case let .answer(reply): reply.answer.hasNoResult
        default: false
        }
    }

    /// An AMS needs more time for its answer than the printer.
    var confirmationSeconds: Int {
        switch self {
        case .load, .unload, .dry, .stopDrying: 40
        case let .answer(reply) where reply.answer.movesFilament: 40
        default: 10
        }
    }

    /// The status shows the result of the command.
    func isDone(_ status: PrinterStatus) -> Bool {
        switch self {
        case .pause: status.phase != .printing && status.phase != .preparing
        case .resume: status.phase != .paused
        case .stop: !status.phase.hasPrint
        case let .light(isOn): status.isLightOn == isOn
        case let .speed(speed): status.speed == speed
        case let .heat(heater, target): Int(heater.value(in: status)?.target ?? 0) == target
        // The printer has 16 speeds, so it reports a near value.
        case let .fan(fan, speed): status.fans[fan].map { abs($0 - speed) <= 7 } ?? true
        case let .load(slot): status.isChangingFilament || status.isLoaded(slot)
        case let .unload(slot): status.isChangingFilament || !status.isLoaded(slot)
        case let .dry(unit, _, _): status.dryer(unit)?.isOn ?? true
        case let .stopDrying(unit): !(status.dryer(unit)?.isOn ?? false)
        case .skip, .move: false
        case .clearPlate: !status.needsClearPlate
        case .clearProblems: status.problems.isEmpty
        case let .answer(reply): reply.isDone(status)
        case let .check(check, isOn, sensitivity):
            status.checks?.isOn(check) == isOn && (check != .spaghetti || status.checks?.sensitivity == sensitivity)
        }
    }

    func isPossible(_ status: PrinterStatus) -> Bool {
        if self == .clearPlate {
            return status.needsClearPlate
        }
        guard status.phase != .offline else { return false }
        return switch self {
        case .pause: status.phase == .printing || status.phase == .preparing
        case .resume: status.phase == .paused
        case .stop: status.phase.hasPrint
        case .light: status.isLightOn != nil
        case .speed: status.phase == .printing || status.phase == .paused
        case let .heat(heater, _):
            status.canHeat && heater.value(in: status) != nil && (heater != .chamber || status.hasChamberHeater)
        case let .fan(fan, _): status.fans[fan] != nil
        case let .load(slot): status.canLoad(slot)
        case let .unload(slot): status.canChangeFilament && status.isLoaded(slot)
        case let .dry(unit, _, _): status.canDry(unit)
        case let .stopDrying(unit): status.canDry && status.dryer(unit)?.isOn == true
        case .skip: status.canSkip
        case .move: status.canHeat && !status.isChangingFilament
        case .clearPlate: true
        case .clearProblems: !status.problems.isEmpty
        case let .answer(reply): reply.isOpen(in: status)
        case .check: status.checks != nil
        }
    }

    func perform(_ client: BambuddyClient, printer: Int, status: PrinterStatus) async throws {
        switch self {
        case .pause: try await client.pause(printer)
        case .resume: try await client.resume(printer)
        case .stop: try await client.stop(printer)
        case let .light(isOn): try await client.setLight(isOn, printer: printer)
        case let .speed(speed): try await client.setSpeed(speed, printer: printer)
        case let .heat(heater, target): try await Self.heat(heater, target, client, printer, status)
        case let .fan(fan, speed): try await client.setFan(fan, speed: speed, printer: printer)
        case let .load(slot): try await client.load(slot: slot, nozzle: status.loadNozzle, printer: printer)
        case let .unload(slot): try await client.unload(slot: slot, printer: printer)
        case let .dry(unit, temperature, hours):
            try await client.startDrying(unit: unit, temperature: temperature, hours: hours, printer: printer)
        case let .stopDrying(unit): try await client.stopDrying(unit: unit, printer: printer)
        case let .skip(objects): try await client.skip(objects: objects, printer: printer)
        case let .move(move): try await move.perform(client, printer: printer)
        case .clearPlate: try await client.clearPlate(printer)
        case .clearProblems: try await client.clearProblems(printer)
        case let .answer(reply):
            try await client.answer(reply.answer, code: reply.code, job: reply.job, printer: printer)
        case let .check(check, isOn, sensitivity):
            try await client.setCheck(check, isOn: isOn, sensitivity: sensitivity, printer: printer)
        }
    }

    private static func heat(
        _ heater: Heater, _ target: Int, _ client: BambuddyClient, _ printer: Int, _ status: PrinterStatus,
    ) async throws {
        switch heater {
        // With two nozzles, the first value of the status is the left nozzle, and the server gives it the number 1.
        case .nozzle:
            try await client.setNozzle(target, nozzle: status.secondNozzle == nil ? 0 : 1, printer: printer)
        case .secondNozzle: try await client.setNozzle(target, nozzle: 0, printer: printer)
        case .bed: try await client.setBed(target, printer: printer)
        case .chamber: try await client.setChamber(target, printer: printer)
        }
    }
}

public extension PrinterStatus {
    /// No print runs, so a change of the temperature cannot damage one.
    var canHeat: Bool {
        phase == .idle || phase == .finished || phase == .failed
    }

    var canChangeFilament: Bool {
        canHeat && !isChangingFilament
    }

    /// The first layer must be complete, and one object must be left.
    var canSkip: Bool {
        (phase == .printing || phase == .paused) && (layer ?? 0) > 1 && objectCount > 1
    }

    func allows(_ command: PrinterCommand) -> Bool {
        command.isPossible(self)
    }

    func slot(_ id: Int) -> FilamentSlot? {
        slots.first { $0.id == id }
    }

    func isLoaded(_ slot: Int) -> Bool {
        self.slot(slot)?.isLoaded ?? false
    }

    /// A printer with a rack loads only from its AMS.
    func canLoad(_ id: Int) -> Bool {
        guard canChangeFilament, let slot = slot(id), !slot.isEmpty, !slot.isLoaded else { return false }
        return !hasRack || units.contains { $0.rack != nil && $0.slots.contains(slot) }
    }

    func dryer(_ unit: Int) -> Dryer? {
        units.first { $0.id == unit }?.dryer
    }

    func canDry(_ unit: Int) -> Bool {
        guard canDry, !phase.hasPrint || canDryDuringPrint, let dryer = dryer(unit) else { return false }
        return !dryer.isOn && dryer.obstacle == nil
    }
}
