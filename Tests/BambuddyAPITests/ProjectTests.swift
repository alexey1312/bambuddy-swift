@testable import BambuddyAPI
import Foundation
import Testing

@Suite("Projects of the server")
struct ProjectTests {
    private func decode<Value: Decodable>(_: Value.Type, _ json: String) throws -> Value {
        try JSONDecoder().decode(Value.self, from: Data(json.utf8))
    }

    private func body(_ change: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try String(decoding: encoder.encode(change), as: UTF8.self)
    }

    @Test("The list and the page of a project give the same values")
    func values() throws {
        let short = try decode(Project.self, """
        {"id": 4, "name": "Lamp", "description": null, "color": "#22b69e", "status": "completed", "target_count": 3,
         "target_parts_count": null, "tags": "home, light,", "due_date": "2026-12-31T00:00:00", "priority": "urgent",
         "archive_count": 5, "completed_count": 4, "failed_count": 1, "queue_count": 2, "parent_id": 1,
         "archives": [{"id": 9, "print_name": "Base", "thumbnail_path": "a.png", "status": "completed"},
                      {"id": 8, "print_name": "Arm", "thumbnail_path": null, "status": "failed"}],
         "cover_image_filename": "cover.png"}
        """)
        let full = try decode(Project.self, """
        {"id": 4, "name": "Lamp", "status": "completed", "target_count": 3, "notes": "Dry the filament",
         "stats": {"total_archives": 5, "completed_prints": 4, "failed_prints": 1, "queued_prints": 1,
                   "in_progress_prints": 1}}
        """)
        #expect(short.color == "22B69E" && short.tags == ["home", "light"] && short.dueDay == "2026-12-31")
        #expect(short.priority == .urgent && short.status == .completed && short.previews == [9] && short.hasImage)
        #expect(full.notes == "Dry the filament")
        for project in [short, full] {
            #expect(project.prints == 5 && project.completed == 4 && project.failed == 1 && project.queued == 2)
            #expect(try #require(project.progress) == (4, 3))
        }
    }

    @Test("Unknown words of a newer server do not remove the project")
    func unknown() throws {
        let project = try decode(Project.self, #"{"id": 1, "status": "paused", "priority": "blocker"}"#)
        #expect(project.status == .active && project.priority == .normal && project.progress == nil)
    }

    @Test("A change has only the changed values, and null removes a value")
    func change() throws {
        var change = ProjectChange()
        change.dueDay = .set("2027-01-05")
        #expect(try body(change) == #"{"due_date":"2027-01-05T00:00:00"}"#)
        change.dueDay = .clear
        change.tags = .clear
        change.link = .clear
        change.budget = .clear
        #expect(try body(change) == #"{"budget":null,"due_date":null,"tags":null,"url":null}"#)
        var part = PartChange()
        part.acquired = 3
        #expect(try body(part) == #"{"quantity_acquired":3}"#)
    }

    @Test("Only a web page is a link", arguments: [
        ("https://example.com/a", true), ("HTTP://example.com", true), ("javascript:alert(1)", false),
        ("file:///etc/passwd", false), ("example.com", false), ("https://", false), ("", false),
    ])
    func link(text: String, isPage: Bool) {
        #expect((WebLink.url(text) != nil) == isPage)
    }
}
