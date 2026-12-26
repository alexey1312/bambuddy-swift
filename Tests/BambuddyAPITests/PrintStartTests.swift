@testable import BambuddyAPI
import Foundation
import Testing

@Suite("Print start")
struct PrintStartAPITests {
    private func body(_ order: some Encodable) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(order)) as? [String: Any])
    }

    @Test("A plate with its colors")
    func plate() throws {
        let json = """
        {"index": 2, "name": "Lid", "has_thumbnail": true, "print_time_seconds": 600, "filament_used_grams": 36.5,
         "filaments": [{"slot_id": 3, "type": "PETG", "color": "#FF853D", "used_grams": 36.5}], "objects": []}
        """
        let plate = try JSONDecoder().decode(PrintPlate.self, from: Data(json.utf8))
        #expect(plate == PrintPlate(
            id: 2, name: "Lid", seconds: 600, grams: 36.5, hasImage: true,
            filaments: [PlateFilament(id: 3, material: "PETG", color: "FF853D", grams: 36.5)],
        ))
    }

    @Test("The place in the mapping is the number of the filament")
    func mapping() throws {
        var order = PrintOrder(source: .file(7), printer: 1)
        order.plate = 1
        order.trays = [1: 0, 3: 1]
        order.copies = 2
        order.startsAt = Date(timeIntervalSince1970: 1_800_000_000)
        let sent = try body(order)
        #expect(sent["library_file_id"] as? Int == 7)
        #expect(sent["archive_id"] == nil)
        #expect(sent["ams_mapping"] as? [Int] == [0, -1, 1])
        #expect(sent["plate_id"] as? Int == 1)
        #expect(sent["quantity"] as? Int == 2)
        #expect(sent["scheduled_time"] as? String == "2027-01-15T08:00:00Z")
    }

    @Test("Only the changed options go to the server")
    func options() throws {
        var order = PrintOrder(source: .archive(5), printer: 1)
        order.options.hasTimelapse = true
        let sent = try body(order)
        #expect(Set(sent.keys) == ["archive_id", "printer_id", "quantity", "manual_start", "timelapse"])
        #expect(sent["timelapse"] as? Bool == true)
    }

    @Test("A slice has one profile and one color for each filament")
    func slice() throws {
        func preset(_ name: String) throws -> SlicePreset {
            try JSONDecoder().decode(
                SlicePreset.self, from: Data(#"{"id":"\#(name)","name":"\#(name)","source":"standard"}"#.utf8),
            )
        }
        let order = try SliceOrder(
            printer: preset("A1"), process: preset("0.2"), filaments: [preset("PLA"), preset("PETG")],
            colors: ["4281DC", nil], plate: 2, usesFileSettings: false,
        )
        let sent = try body(order.body)
        #expect((sent["filament_presets"] as? [[String: Any]])?.compactMap { $0["id"] as? String } == ["PLA", "PETG"])
        #expect(sent["plate"] as? Int == 2)
    }
}
