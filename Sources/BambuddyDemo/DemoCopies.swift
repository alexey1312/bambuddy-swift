import BambuddyAPI
import Foundation

public extension DemoServer {
    func partCount(ofProject id: Int) -> Int {
        projects.parts[id]?.count ?? 0
    }

    func folderProject(_ folder: Int) -> Int? {
        maker.projects[folder]
    }
}

/// Templates, pictures and copies of the projects.
extension DemoServer {
    /// nil when the path is not for a copy.
    func copyRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse? {
        guard parts.count > 1 else { return nil }
        switch (entry.method, parts[1], parts.count > 2 ? parts[2] : "") {
        case ("GET", "templates", _):
            return Self.json(projects.items.filter { $0["is_template"] as? Bool == true })
        case let ("POST", "from-template", id):
            return copy(Int(id), isTemplate: false)
        case let ("POST", id, "create-template"):
            return copy(Int(id), isTemplate: true)
        case ("POST", "import", _):
            guard incoming != nil else { return Self.error(422, "The request has no file") }
            projects.serial += 1
            let new = DemoProjects.project(projects.serial, "Imported shelf", "4281DC", ["notes": "From a file."])
            projects.items.insert(new, at: 0)
            return Self.json(new)
        case let (method, id, "cover-image"):
            guard let index = projects.items.firstIndex(where: { $0["id"] as? Int == Int(id) }) else { return nil }
            if method == "GET" {
                return HTTPResponse(status: 200, body: DemoPictures.model("box"))
            }
            projects.serial += 1
            projects.items[index]["cover_image_filename"] = method == "DELETE"
                ? NSNull() : "cover_\(projects.serial).jpg"
            return Self.json(["status": "success"])
        case let ("GET", id, "export"):
            guard let project = projects.items.first(where: { $0["id"] as? Int == Int(id) }) else { return nil }
            let data = Self.json(["name": project["name"] ?? "", "bom_items": projects.parts[Int(id) ?? 0] ?? []])
            // The names of the files are at the end of a ZIP file.
            return entry.query["format"] == "json"
                ? data : HTTPResponse(status: 200, body: Data("PK\u{3}\u{4}project.json".utf8))
        case ("GET", _, "file-progress"): return Self.json([["file_id": 205, "completed_count": 1]])
        default: return nil
        }
    }

    private func copy(_ id: Int?, isTemplate: Bool) -> HTTPResponse {
        guard let id, var project = projects.items.first(where: { $0["id"] as? Int == id }),
              isTemplate || project["is_template"] as? Bool == true
        else { return Self.error(404, "Template not found") }
        projects.serial += 1
        let name = project["name"] as? String ?? ""
        project["id"] = projects.serial
        project["name"] = isTemplate ? name + " (Template)" : name.replacingOccurrences(of: " (Template)", with: "")
        project["is_template"] = isTemplate
        project["status"] = "active"
        for key in ["due_date", "parent_id", "cover_image_filename"] {
            project[key] = nil
        }
        projects.items.insert(project, at: 0)
        projects.parts[projects.serial] = projects.parts[id]?.map { $0.merging(["quantity_acquired": 0]) { $1 } }
        return Self.json(project)
    }
}
