@testable import BambuddyAPI
import Foundation
import Testing

@Suite("Server address")
struct ServerAddressTests {
    @Test(arguments: [
        ("192.168.1.20:8000", "http://192.168.1.20:8000"),
        ("prints.example.com/bambuddy/", "https://prints.example.com/bambuddy"),
        ("http://prints.example.com:8000/api/v1/", "http://prints.example.com:8000"),
        ("  bambuddy.local  ", "http://bambuddy.local"),
        ("nas:8449", "http://nas:8449"),
        ("100.100.1.2", "http://100.100.1.2"),
        ("8.8.8.8", "https://8.8.8.8"),
        ("[fd00::1]:8000", "http://[fd00::1]:8000"),
        ("HTTPS://Prints.example.com", "https://Prints.example.com"),
    ])
    func accepted(input: String, expected: String) {
        #expect(ServerAddress(input)?.text == expected)
    }

    @Test(arguments: ["", "not an address", "ftp://host", "http://", "http://user:secret@host"])
    func refused(input: String) {
        #expect(ServerAddress(input) == nil)
    }

    @Test("Only a public address without encryption is exposed")
    func exposed() {
        #expect(ServerAddress("http://prints.example.com")?.isExposed == true)
        #expect(ServerAddress("https://prints.example.com")?.isExposed == false)
        #expect(ServerAddress("http://192.168.1.2")?.isExposed == false)
    }
}

@Suite("Library and virtual printers")
struct LibraryDecodingTests {
    private func decode<Value: Decodable>(_: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder().decode(Value.self, from: Data(json.utf8))
    }

    @Test("A tree of folders becomes a list with each parent before its children")
    func folders() throws {
        let tree = try decode(FolderPayload.self, """
        {"id":1,"name":"Home","parent_id":null,"file_count":2,"children":[
          {"id":2,"name":"Kitchen","parent_id":1,"children":[{"id":3,"name":"Hooks","parent_id":2}]},{"name":"no id"}]}
        """)
        #expect(tree.folders.map(\.id) == [1, 2, 3])
        #expect(tree.folders.map(\.parentID) == [nil, 1, 2])
    }

    @Test(arguments: [
        ("Vase.gcode.3mf", "Vase", "G-code", true, false), ("Vase.3mf", "Vase", "3MF", false, true),
        ("part.STL", "part", "STL", false, true), ("notes.pdf", "notes.pdf", "PDF", false, false),
        ("no ending", "no ending", "?", false, false),
    ])
    func names(name: String, title: String, kind: String, isSliced: Bool, canSlice: Bool) {
        let file = StoredFile(id: 1, filename: name)
        #expect(file.title == title)
        #expect(file.isSliced == isSliced)
        #expect(file.canSlice == canSlice)
        #expect(file.kind == kind)
    }

    @Test(arguments: [
        ("review", VirtualPrinter.Mode.review), ("print_queue", .queue), ("queue", .queue), ("immediate", .library),
        ("archive", .library), ("proxy", .proxy), ("new_mode", .other),
    ])
    func modes(name: String, mode: VirtualPrinter.Mode) throws {
        let answer = try decode(VirtualPrintersPayload.self, """
        {"printers":[{"id":1,"name":"Inbox","enabled":true,"mode":"\(name)","model":"N1","model_name":null,
        "library_folder_id":7,"status":{"running":true,"pending_files":2}},{"name":"no id"}],"models":{}}
        """)
        #expect(answer.printers == [
            VirtualPrinter(id: 1, name: "Inbox", model: "N1", mode: mode, folderID: 7),
        ])
    }

    @Test("A waiting file has the name that a person gave it")
    func upload() throws {
        let upload = try decode(PendingUpload.self, """
        {"id":4,"filename":"a_b.gcode.3mf","display_name":"Vase","file_size":1200,"uploaded_at":"2026-12-24T10:00:00"}
        """)
        #expect(upload.title == "Vase")
        #expect(upload.date != nil)
        #expect(try decode(PendingUpload.self, #"{"id":4,"filename":"a.gcode.3mf"}"#).title == "a")
    }

    @Test func event() {
        #expect(ServerEvent(text: #"{"type":"library_files_changed","data":{}}"#) == .libraryChanged)
    }
}

@Suite("Records")
struct RecordDecodingTests {
    private func decode<Value: Decodable>(_: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder().decode(Value.self, from: Data(json.utf8))
    }

    @Test("A run takes the measured time, also when it is zero", arguments: [
        (#""actual_time_seconds":0,"print_time_seconds":900"#, 0), (#""print_time_seconds":900"#, 900), (#""x":1"#, 0),
    ])
    func seconds(fields: String, seconds: Int) throws {
        let run = try decode(PrintRun.self, #"{"status":"aborted","created_at":"2026-12-24T10:00:00",\#(fields)}"#)
        #expect(run.seconds == seconds)
        #expect(run.result == .failed)
        #expect(throws: DecodingError.self) { try decode(PrintRun.self, "{}") }
    }

    @Test("Each unit of a task has its own rest", arguments: [
        ("hours", 5.0), ("days", 6.0), ("prints", 7.0), ("grams", 7.0),
    ])
    func care(unit: String, left: Double) throws {
        let task = try decode(CareTaskPayload.self, """
        {"id":1,"maintenance_type_name":"Clean","interval_type":"\(unit)","interval_hours":10,"hours_until_due":5,
        "days_until_due":6,"count_until_due":7,"is_due":false,"is_warning":true}
        """).task
        #expect(task.left == left)
        #expect(task.isSoon)
    }

    @Test("A disabled task is not visible")
    func disabledTask() throws {
        let tasks = try decode(CarePayload.self, """
        {"maintenance_items":[{"id":1,"enabled":false,"maintenance_type_name":"A"},
        {"id":2,"maintenance_type_name":"B"}]}
        """).tasks
        #expect(tasks.map(\.id) == [2])
    }

    @Test("A plug that does not answer has no state")
    func plug() throws {
        #expect(try decode(PlugStatusPayload.self, #"{"state":"OFF","reachable":false}"#).isOn == nil)
        #expect(try decode(PlugStatusPayload.self, #"{"state":"on","reachable":true}"#).isOn == true)
        #expect(try !decode(SmartPlug.self, #"{"id":1,"name":"Meter","plug_type":"mqtt"}"#).hasSwitch)
    }

    @Test("Only a video that the device plays counts as a timelapse", arguments: [
        ("\"a/b.mp4\"", true), ("\"a/b.avi\"", false), ("null", false),
    ])
    func timelapse(path: String, hasTimelapse: Bool) throws {
        #expect(try decode(ArchivedPrint.self, #"{"id":1,"timelapse_path":\#(path)}"#).hasTimelapse == hasTimelapse)
    }
}

@Suite("Tools of a printer")
struct ToolDecodingTests {
    private func status(_ json: String) throws -> PrinterStatus {
        try JSONDecoder().decode(StatusPayload.self, from: Data(json.utf8)).status
    }

    @Test("A request to clear the plate has no meaning during the next print", arguments: [
        ("FINISH", true), ("IDLE", true), ("RUNNING", false), ("PAUSE", false), ("PREPARE", false),
    ])
    func plate(state: String, isVisible: Bool) throws {
        let status = try status(#"{"connected":true,"state":"\#(state)","awaiting_plate_clear":true}"#)
        #expect(status.needsClearPlate == isVisible)
    }

    @Test("Each type of AMS has its own numbers", arguments: [
        (#""id":1,"ams_type":3"#, 5), (#""id":128,"is_ams_ht":true"#, 128), (#""id":6,"ams_type":5"#, 25),
        (#""id":32,"ams_type":6"#, 29), (#""id":32"#, 29), (#""id":33,"ams_type":7"#, 38),
    ])
    func numbers(unit: String, number: Int) throws {
        let status = try status(#"{"connected":true,"ams":[{\#(unit),"tray":[{"id":1,"tray_type":"PLA"}]}]}"#)
        #expect(status.slots.map(\.id) == [number])
    }

    @Test("The loaded slots come from the slot of the printer, of each nozzle and of the rack")
    func loaded() throws {
        let trays = #""tray":[{"id":0,"tray_type":"PLA"},{"id":1,"tray_type":"PLA"},{"id":2,"tray_type":"PLA"}]"#
        let two = try status("""
        {"connected":true,"tray_now":0,"extruder_slots":{"0":{"ams_id":0,"slot_id":0,"has_filament":true},
        "1":{"ams_id":0,"slot_id":2,"has_filament":true}},"ams":[{"id":0,\(trays)}]}
        """)
        #expect(two.slots.filter(\.isLoaded).map(\.id) == [0, 2])
        let rack = try status("""
        {"connected":true,"tray_now":255,"ams":[{"id":32,"ams_type":6,"tray":[
        {"id":0,"tray_type":"PLA","in_hotend":true},{"id":1,"tray_type":"PLA","in_hotend":false}]}]}
        """)
        #expect(rack.slots.map(\.isLoaded) == [true, false])
        #expect(rack.hasRack)
    }

    @Test("Fans, dryer and heater")
    func tools() throws {
        let status = try status("""
        {"connected":true,"cooling_fan_speed":40,"big_fan1_speed":null,"left_aux_fan_speed":7,"ams_status_main":1,
        "supports_chamber_heater":true,"supports_drying":true,"printable_objects_count":3,"active_extruder":1,
        "fila_switch":{"installed":true},"ams":[
        {"id":0,"module_type":"n3f","dry_time":90,"dry_target_temp":55,"dry_sf_reason":[6]},
        {"id":128,"module_type":"n3s","dry_time":0,"dry_sf_reason":[0,3]},
        {"id":1,"module_type":"ams"},{"id":2,"module_type":"n3f","dry_time":60,"dry_countdown_stalled":true}]}
        """)
        #expect(status.fans == [.part: 40, .secondAux: 7])
        #expect(status.isChangingFilament)
        #expect(status.hasChamberHeater)
        #expect(status.loadNozzle == 1)
        #expect(status.objectCount == 3)
        #expect(status.units.map(\.dryer?.limit) == [65, 85, nil, 65])
        #expect(status.units.map(\.dryer?.minutes) == [90, 0, nil, 0])
        #expect(status.units.map(\.dryer?.obstacle) == [nil, .filamentAtOutlet, nil, nil])
    }

    @Test("The plan takes the safe temperature")
    func plan() throws {
        func plan(_ json: String) throws -> DryingPlan {
            try JSONDecoder().decode(DryingPlan.self, from: Data(json.utf8))
        }
        #expect(try plan(#"{"temp":65,"hours":12,"inlet_safe_temp":50}"#) == DryingPlan(temperature: 50, hours: 12))
        #expect(try plan(#"{"temp":65,"hours":null}"#) == DryingPlan(temperature: 65))
    }
}

@Suite("Decoding")
struct DecodingTests {
    private func status(_ json: String) throws -> PrinterStatus {
        try JSONDecoder().decode(StatusPayload.self, from: Data(json.utf8)).status
    }

    @Test("The checks of the printer have their own names, and an old server has none")
    func checks() throws {
        let checks = try status("""
        {"connected":true,"state":"IDLE","print_options":
         {"first_layer_inspector":true,"spaghetti_detector":false,"halt_print_sensitivity":"high"}}
        """).checks
        #expect(checks == PrintChecks(firstLayer: true, spaghetti: false, sensitivity: .high))
        #expect(try status(#"{"connected":true,"print_options":null}"#).checks == nil)
    }

    @Test("An empty status is an offline printer")
    func empty() throws {
        #expect(try status("{}").phase == .offline)
    }

    @Test(arguments: [
        (#"{"connected":true,"state":"CALIBRATING"}"#, PrinterPhase.busy),
        (#"{"connected":true,"state":"unknown"}"#, .unknown),
        (#"{"connected":false,"state":"RUNNING"}"#, .offline),
        (#"{"connected":true,"state":"PAUSE"}"#, .paused),
        (#"{"connected":true,"state":17}"#, .unknown),
    ])
    func phases(json: String, phase: PrinterPhase) throws {
        #expect(try status(json).phase == phase)
    }

    @Test("Nulls, texts instead of numbers and unknown fields do not damage the status")
    func tolerant() throws {
        let status = try status("""
        {"connected":true,"state":"RUNNING","progress":"46.5","remaining_time":null,"layer_num":12,"total_layers":0,
         "temperatures":{"nozzle":219.6,"nozzle_target":220,"bed":null,"door":"open"},"new_field":{"a":[1]},
         "hms_errors":[{"code":"0x1","severity":0},{"severity":1},
                       {"code":"0x2","full_code":"0700","severity":1,"actions":["retry"]}],
         "tray_now":255}
        """)
        #expect(status.progress == 46.5)
        #expect(status.remainingMinutes == nil)
        #expect(status.totalLayers == nil)
        #expect(status.nozzle == Temperature(219.6, target: 220))
        #expect(status.bed == nil)
        #expect(status.problems.map(\.code) == ["0700"])
        #expect(status.needsUser)
        #expect(status.activeSlot == nil)
    }

    @Test("The app knows each answer that the server sends to the printer")
    func answers() throws {
        let names = [
            "RESUME_PRINTING", "RESUME_PRINTING_PROBELM_SOLVED", "PROBLEM_SOLVED_RESUME", "FILAMENT_LOAD_RESUME",
            "PROCEED", "DBL_CHECK_RESUME", "RESUME_PRINTING_DEFECTS", "IGNORE_RESUME",
            "IGNORE_NO_REMINDER_NEXT_TIME", "DONT_REMIND_NEXT_TIME", "STOP_PRINTING", "CONTINUE",
            "RETRY_FILAMENT_EXTRUDED", "RETRY_PROBLEM_SOLVED", "DBL_CHECK_RETRY", "FILAMENT_EXTRUDED",
            "DBL_CHECK_DONE", "ABORT", "OK_BUTTON", "DBL_CHECK_OK", "NO_REMINDER_NEXT_TIME", "REFRESH_NOZZLE",
            "STOP_DRYING", "DISABLE_PURIFICATION", "TURN_OFF_FIRE_ALARM", "JUMP_TO_LIVEVIEW",
        ]
        #expect(names.allSatisfy { ProblemAnswer(rawValue: $0) != nil })
        #expect(ProblemAnswer.allCases.count == names.count)
        let status = try status("""
        {"connected":true,"state":"PAUSE","hms_errors":[
          {"code":"0x8051","full_code":"05008051","severity":2,"job_id":"77",
           "actions":["IGNORE_RESUME","RESUME_PRINTING","CHECK_ASSISTANT","PROCEED",5]}]}
        """)
        // Two answers with the same button give one button.
        #expect(status.problems[0].answers == [.ignoreResume, .resume])
        #expect(status.problems[0].job == "77")
        #expect(!status.problems[0].needsDisplay)
    }

    @Test("The app suggests a home network and never a network of a container", arguments: [
        ("192.168.7.20:8000", [], "192.168.7.0/24"), ("100.70.1.2", ["172.18.0.0/16", "10.0.5.0/24"], "10.0.5.0/24"),
        ("bambuddy.example.com", ["172.18.0.0/16"], nil), ("nas.local", ["10.0.0.0/8"], nil),
    ] as [(String, [String], String?)])
    func subnets(address: String, networks: [String], subnet: String?) throws {
        #expect(try Subnet.suggestion(for: #require(ServerAddress(address)), networks: networks)?.text == subnet)
    }

    @Test("The slots have the tray number of the printer")
    func slots() throws {
        let status = try status("""
        {"connected":true,"state":"IDLE","tray_now":5,"ams":[
          {"id":1,"humidity":3,"tray":[{"id":0,"tray_type":"PLA","tray_color":"FF853DFF","remain":80},
                                        {"id":1,"tray_type":"","remain":0},{"tray_type":"broken"}]},
          {"id":128,"is_ams_ht":true,"tray":[{"id":0,"tray_type":"PA-CF","remain":-1}]}],
         "vt_tray":[{"id":254,"tray_type":"TPU","tray_color":"00000000"}]}
        """)
        #expect(status.units.map { $0.slots.map(\.id) } == [[4, 5], [128]])
        #expect(status.units[0].slots[0].color == "FF853D")
        #expect(status.units[0].slots[1].isEmpty)
        #expect(status.units[1].slots[0].remaining == nil)
        #expect(status.external.map(\.id) == [254])
        #expect(status.activeSlot == 5)
    }

    @Test("One incorrect element does not remove the others")
    func list() throws {
        let json = #"[{"id":1,"name":"A"},{"name":"no id"},null,7,{"id":2}]"#
        let printers = try JSONDecoder().decode(LenientList<Printer>.self, from: Data(json.utf8)).items
        #expect(printers.map(\.name) == ["A", "#2"])
    }

    @Test(arguments: [
        "2026-12-24T01:02:03", "2026-12-24T01:02:03.123456",
        "2026-12-24 01:02:03Z", "2026-12-24T06:02:03+05:00",
    ])
    func dates(text: String) {
        #expect(ServerDate.parse(text) == Date(timeIntervalSince1970: 1_798_074_123))
    }

    @Test("The reason of the server: a text, an object or a list")
    func reasons() {
        func reason(_ text: String) -> String? {
            BambuddyClient.reason(Data(text.utf8))
        }
        #expect(reason(#"{"detail":"No"}"#) == "No")
        #expect(reason(#"{"detail":{"code":"insufficient_filament","message":"Low"}}"#) == "Low")
        #expect(reason(#"{"detail":[{"loc":["query"],"msg":"Too short"}]}"#) == "Too short")
        #expect(reason("<html>") == nil)
    }

    @Test("Messages of the WebSocket")
    func events() {
        #expect(ServerEvent(text: #"{"type":"print_complete","data":{}}"#) == .archiveChanged)
        #expect(ServerEvent(text: #"{"type":"spool_auto_assigned"}"#) == .inventoryChanged)
        #expect(ServerEvent(text: #"{"type":"queue_item_failed"}"#) == .queueChanged)
        #expect(ServerEvent(text: "garbage") == .other)
        guard case let .status(id, status) = ServerEvent(
            text: #"{"type":"printer_status","printer_id":4,"data":{"connected":true,"state":"RUNNING"}}"#,
        ) else {
            Issue.record("Not a status")
            return
        }
        #expect(id == 4)
        #expect(status.phase == .printing)
    }
}

@Suite("Slots of the inventory")
struct SlotNumberTests {
    @Test("Each place has the numbers that the server uses", arguments: [
        (#""ams":[{"id":1,"ams_type":3,"tray":[{"id":0},{"id":2}]}]"#, 6, 1, 2),
        (#""ams":[{"id":128,"is_ams_ht":true,"tray":[{"id":0}]}]"#, 128, 128, 0),
        (#""ams":[{"id":6,"ams_type":5,"tray":[{"id":1}]}]"#, 25, 6, 1),
        (#""ams":[{"id":32,"ams_type":6,"tray":[{"id":1}]}]"#, 29, 32, 1),
        (#""vt_tray":[{"id":254},{"id":255}]"#, 254, 255, 0),
        (#""vt_tray":[{"id":254},{"id":255}]"#, 255, 255, 1),
        (#""vt_tray":[{"id":254},{"id":247}]"#, 247, 255, 2),
    ])
    func place(json: String, id: Int, unit: Int, slot: Int) throws {
        let event = ServerEvent(
            text: #"{"type":"printer_status","printer_id":4,"data":{"connected":true,\#(json)}}"#,
        )
        guard case let .status(printer, status) = event else {
            Issue.record("Not a status")
            return
        }
        let place = try #require(status.place(of: id, printer: printer))
        #expect(place == SlotPlace(printer: 4, unit: unit, slot: slot))
        #expect(status.slot(at: place)?.id == id)
        #expect(status.place(of: 99, printer: printer) == nil)
    }
}

@Suite("MJPEG")
struct MJPEGTests {
    @Test("Images in parts, with headers between them")
    func images() {
        let first: [UInt8] = [0xFF, 0xD8, 1, 2, 0xFF, 0x00, 3, 0xFF, 0xD9]
        let second: [UInt8] = [0xFF, 0xD8, 9, 0xFF, 0xD9]
        let header = Array("\r\n--frame\r\nContent-Type: image/jpeg\r\n\r\n".utf8)
        var parser = MJPEGParser()
        let images = (header + first + header + second + [0xFF, 0xD8, 5]).compactMap { parser.append($0) }
        #expect(images == [Data(first), Data(second)])
    }
}

@Suite("Calibration")
struct CalibrationPartTests {
    private static let always: [CalibrationPart] = [.bedLevel, .vibration]

    /// Each line of the table, with the names and the codes that a server sends.
    @Test(arguments: [
        ("X1", [CalibrationPart.motorNoise]), ("X1C", [.motorNoise]), ("X1E", []), ("P1P", [.motorNoise]),
        ("P1S", [.motorNoise]), ("P2S", [.motorNoise, .hotBed]), ("A1", [.motorNoise]), ("A1 Mini", [.motorNoise]),
        ("A2L", [.motorNoise, .hotBed]), ("X2D", [.nozzleOffset, .hotBed]), ("H2S", [.hotBed]),
        ("H2C", [.nozzleOffset, .hotBed]), ("H2D", [.nozzleOffset, .hotBed]), ("H2D Pro", [.nozzleOffset, .hotBed]),
        ("H3C", [.nozzleOffset]), ("P3C", [.nozzleOffset]), ("N7", [.motorNoise, .hotBed]),
        ("Bambu Lab A1 mini", [.motorNoise]), ("Z9", []),
    ] as [(String, [CalibrationPart])])
    func models(name: String, extra: [CalibrationPart]) {
        #expect(CalibrationPart.parts(of: name, hasTwoNozzles: false) == Self.always + extra)
    }

    @Test("A second nozzle in the status is sufficient for its calibration")
    func secondNozzle() {
        #expect(CalibrationPart.parts(of: nil, hasTwoNozzles: true) == Self.always + [.nozzleOffset])
    }
}

@Suite("Firmware")
struct FirmwareInfoTests {
    @Test(arguments: [
        ("01.09.00.00", "01.08.02.00", true), ("01.10.00.00", "01.09.00.00", true),
        ("01.08.02.00", "01.08.02.00", false), ("01.08", "01.08.00.00", false),
        ("01.08.00.00", "01.09.00.00", false), ("beta", "01.08.00.00", nil), ("", "01.08", nil),
    ] as [(String, String, Bool?)])
    func versions(new: String, old: String, isNewer: Bool?) {
        #expect(FirmwareInfo.isNewer(new, than: old) == isNewer)
    }

    @Test("An empty text is not a version and not a note")
    func empty() throws {
        let json = Data(#"{"current_version":null,"latest_version":"","release_notes":" \n"}"#.utf8)
        #expect(try JSONDecoder().decode(FirmwarePayload.self, from: json).info == FirmwareInfo())
    }

    @Test("The request waits for a slow server")
    func slow() async throws {
        let transport = RecordingTransport()
        let client = try BambuddyClient(
            address: #require(ServerAddress("http://nas:8000")), credential: .none, transport: transport,
        )
        _ = try await client.firmware(of: 3)
        let request = try #require(await transport.requests.first)
        #expect(request.isSlow)
        #expect(request.url.path().hasSuffix("firmware/updates/3"))
    }
}

private actor RecordingTransport: BambuddyTransport {
    private(set) var requests: [HTTPRequest] = []

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        requests.append(request)
        return HTTPResponse(status: 200, body: Data(#"{"latest_version":"01.02"}"#.utf8))
    }

    nonisolated func webSocket(_: URL) -> AsyncThrowingStream<String, any Error> {
        AsyncThrowingStream { $0.finish() }
    }

    nonisolated func imageStream(_: HTTPRequest) -> AsyncThrowingStream<Data, any Error>? {
        nil
    }
}
