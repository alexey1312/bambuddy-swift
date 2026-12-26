import Foundation

/// The checks of a printer. The server shows a wish for 3 seconds and then the value of the printer.
public struct DemoChecks: Sendable {
    typealias Value = (firstLayer: Bool, spaghetti: Bool, sensitivity: String)

    static let hold = 3.0

    /// The printer has no such check, so it keeps its value.
    public var refuses = false
    var value: Value = (true, true, "medium")
    var wish: Value?
    var wishEnd = Date.distantPast

    /// A person changes the values on the display of the printer.
    public mutating func set(spaghetti: Bool? = nil, sensitivity: String? = nil) {
        value.spaghetti = spaghetti ?? value.spaghetti
        value.sensitivity = sensitivity ?? value.sensitivity
    }

    func shown(at now: Date) -> Value {
        now < wishEnd ? wish ?? value : value
    }

    mutating func set(_ query: [String: String], at now: Date) {
        var new = value
        let isOn = query["enabled"] == "true"
        if query["module_name"] == "first_layer_inspector" {
            new.firstLayer = isOn
        } else {
            new.spaghetti = isOn
            new.sensitivity = query["sensitivity"] ?? "medium"
        }
        wish = new
        wishEnd = now.addingTimeInterval(Self.hold)
        if !refuses {
            value = new
        }
    }

    func json(at now: Date) -> DemoServer.JSON {
        let shown = shown(at: now)
        return [
            "first_layer_inspector": shown.firstLayer, "spaghetti_detector": shown.spaghetti,
            "halt_print_sensitivity": shown.sensitivity,
        ]
    }
}
