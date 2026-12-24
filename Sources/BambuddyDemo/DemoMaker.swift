import BambuddyAPI
import Foundation

/// The simulated MakerWorld, Bambu Cloud, library and slicer of the demo server.
public struct DemoMaker: Sendable {
    public enum Cloud: Equatable, Sendable {
        case signedIn, signedOut, expired
    }

    /// The model of the demo. It is not a real page of the site.
    public static let example = ModelLink(model: 10001, profile: 456)
    /// A paid model: the import answers 403.
    public static let paid = ModelLink(model: 10003)
    public static let password = "demo-password"
    public static let code = "123456"

    struct File: Sendable {
        var id: Int
        var name: String
        var link: ModelLink?
        var object: DemoObject
        var date: Date
    }

    struct Job: Sendable {
        var id: Int
        var file: Int
        var polls = 0
    }

    var cloud = Cloud.signedIn
    var hasSlicer = true
    var hasCaptcha = false
    /// The reason of the next failed slice job.
    var sliceFailure: String?
    var files: [File] = []
    var jobs: [Job] = []

    static func object(_ model: Int) -> DemoObject? {
        switch model {
        case 10001: DemoContent.planter
        case 10002: DemoContent.lamp
        case 10003: DemoContent.vase
        default: nil
        }
    }

    static func card(_ model: Int, _ object: DemoObject, profile: Int?, files: [Int]) -> DemoServer.JSON {
        let image = "https://makerworld.bblmw.com/demo/\(object.shape).png"
        func plate(_ id: Int, _ name: String, _ machines: [String], height: String, pace: Double) -> DemoServer.JSON {
            let filament: DemoServer.JSON = [
                "type": object.material, "color": "#" + object.color, "usedG": String(object.grams * pace),
            ]
            let names = machines.map { ["devProductName": $0, "nozzleDiameter": 0.4] as DemoServer.JSON }
            return [
                "id": id + 1000, "profileId": id, "title": name, "cover": image, "isDefault": id == 455,
                "prediction": Int(Double(object.minutes) * 60 * pace), "weight": object.grams * pace,
                "instanceFilaments": [filament],
                "extention": ["modelInfo": [
                    "compatibility": names[0], "otherCompatibility": Array(names.dropFirst()),
                    "plates": [["index": 1]], "projectSettings": ["layerHeight": height],
                ]],
            ]
        }
        return [
            "model_id": model, "profile_id": profile ?? NSNull(), "already_imported_library_ids": files,
            "design": [
                "id": model, "title": object.name, "coverUrl": image, "license": "BY-NC",
                "designCreator": ["name": "Demo Maker"],
            ],
            "instances": [
                plate(455, "0.2 mm, strong", ["X1 Carbon", "P1S"], height: "0.2", pace: 1),
                plate(456, "0.28 mm, fast", ["A1", "X1 Carbon", "P1S"], height: "0.28", pace: 0.7),
            ],
        ]
    }

    static var presets: DemoServer.JSON {
        func preset(_ name: String, _ printers: [String]? = nil) -> DemoServer.JSON {
            ["id": name, "name": name, "source": "standard", "compatible_printers": printers ?? NSNull()]
        }
        let x1 = "Bambu Lab X1 Carbon 0.4 nozzle", a1 = "Bambu Lab A1 0.4 nozzle", p1 = "Bambu Lab P1S 0.4 nozzle"
        return [
            "cloud_status": "ok",
            "standard": [
                "printer": [preset(x1), preset(a1), preset(p1)],
                "process": [
                    preset("0.20mm Standard @BBL X1C", [x1, p1]), preset("0.28mm Extra Draft @BBL X1C", [x1, p1]),
                    preset("0.20mm Standard @BBL A1", [a1]), preset("0.28mm Extra Draft @BBL A1", [a1]),
                ],
                "filament": [
                    preset("Bambu PLA Basic @BBL X1C", [x1, p1]), preset("Bambu PETG HF @BBL X1C", [x1, p1]),
                    preset("Bambu PLA Basic @BBL A1", [a1]),
                ],
            ] as DemoServer.JSON,
        ]
    }
}

public extension DemoServer {
    func setCloud(_ cloud: DemoMaker.Cloud) {
        maker.cloud = cloud
    }

    /// Bambu Cloud asks the network of the server for a CAPTCHA.
    func setCaptcha(_ hasCaptcha: Bool) {
        maker.hasCaptcha = hasCaptcha
    }

    func setSlicer(_ hasSlicer: Bool, failure: String? = nil) {
        maker.hasSlicer = hasSlicer
        maker.sliceFailure = failure
    }
}

extension DemoServer {
    func makerRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        switch parts.last {
        case "status":
            return Self.json([
                "has_cloud_token": maker.cloud != .signedOut, "can_download": maker.cloud == .signedIn,
                "sign_in_expired": maker.cloud == .expired,
            ])
        case "thumbnail":
            let shape = entry.query["url"]?.split(separator: "/").last?.split(separator: ".").first.map(String.init)
            return HTTPResponse(status: 200, body: DemoPictures.model(shape ?? ""))
        case "recent-imports":
            let limit = Int(entry.query["limit"] ?? "") ?? 10
            return Self.json(maker.files.filter { $0.link != nil }.reversed().prefix(limit).map { file in
                [
                    "library_file_id": file.id, "filename": file.name, "folder_id": 1,
                    "source_url": file.link?.url?.absoluteString ?? "", "created_at": file.date.formatted(.iso8601),
                ] as JSON
            })
        case "resolve":
            guard let text = entry.json?["url"] as? String, case let .success(link) = ModelLink.find(in: text) else {
                return Self.error(400, "Not a MakerWorld URL")
            }
            guard let object = DemoMaker.object(link.model) else {
                return Self.error(404, "MakerWorld has no such model")
            }
            let files = maker.files.filter { $0.link?.model == link.model }.map(\.id)
            return Self.json(DemoMaker.card(link.model, object, profile: link.profile, files: files))
        case "import": return importModel(entry)
        default: return Self.error(404, "Not found")
        }
    }

    private func importModel(_ entry: Entry) -> HTTPResponse {
        guard maker.cloud == .signedIn else {
            return Self.error(401, "Bambu Cloud sign-in required")
        }
        guard !maker.hasCaptcha else {
            return Self.error(502, "MakerWorld asked for a CAPTCHA")
        }
        guard let model = entry.json?["model_id"] as? Int, let object = DemoMaker.object(model) else {
            return Self.error(404, "MakerWorld has no such model")
        }
        guard model != DemoMaker.paid.model else {
            return Self.error(403, "This model needs points")
        }
        let link = ModelLink(model: model, profile: entry.json?["profile_id"] as? Int)
        let old = maker.files.first { $0.link == link }
        let file = old ?? addFile(object.name + ".3mf", object, link: link)
        return Self.json([
            "library_file_id": file.id, "filename": file.name, "folder_id": 1, "was_existing": old != nil,
        ])
    }

    private func addFile(_ name: String, _ object: DemoObject, link: ModelLink?) -> DemoMaker.File {
        let file = DemoMaker.File(
            id: 300 + maker.files.count, name: name, link: link, object: object, date: now(),
        )
        maker.files.append(file)
        return file
    }

    func cloudRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        func answer(_ isDone: Bool, _ message: String, _ more: JSON = [:]) -> HTTPResponse {
            Self.json(["success": isDone, "message": message].merging(more) { $1 })
        }
        guard !maker.hasCaptcha else {
            return answer(false, "Bambu Lab asks this network for a CAPTCHA", ["reason": "captcha"])
        }
        switch parts.last {
        case "login":
            guard entry.json?["password"] as? String == DemoMaker.password else {
                return answer(false, "Incorrect email or password")
            }
            // An address that starts with "app" has an authenticator.
            let usesApp = (entry.json?["email"] as? String)?.hasPrefix("app") == true
            return answer(false, "Code required", [
                "needs_verification": true, "verification_type": usesApp ? "totp" : "email",
                "tfa_key": usesApp ? "ticket" : NSNull(),
            ])
        case "verify":
            guard entry.json?["code"] as? String == DemoMaker.code else {
                return answer(false, "Incorrect code")
            }
            maker.cloud = .signedIn
            return answer(true, "Signed in")
        default: return Self.error(404, "Not found")
        }
    }

    func libraryRoute(_ entry: Entry, _ parts: [String]) -> HTTPResponse {
        if parts.last == "add-to-queue" {
            return addFilesToQueue(entry)
        }
        guard parts.count == 4, let file = maker.files.first(where: { $0.id == Int(parts[2]) }) else {
            return Self.error(404, "File not found")
        }
        switch parts[3] {
        case "thumbnail": return HTTPResponse(status: 200, body: DemoPictures.model(file.object.shape))
        case "slicer-token": return Self.json(["token": "download"])
        case "slice":
            guard maker.hasSlicer else { return Self.error(400, "No slicer") }
            let job = DemoMaker.Job(id: 700 + maker.jobs.count, file: file.id)
            maker.jobs.append(job)
            var response = Self.json(["job_id": job.id, "status": "pending"])
            response.status = 202
            return response
        default: return Self.error(404, "Not found")
        }
    }

    /// A job runs for two requests and is then complete.
    func sliceJobRoute(_ parts: [String]) -> HTTPResponse {
        guard let index = maker.jobs.firstIndex(where: { $0.id == Int(parts.last ?? "") }),
              let source = maker.files.first(where: { $0.id == maker.jobs[index].file })
        else { return Self.error(404, "Slice job not found or expired") }
        maker.jobs[index].polls += 1
        let id = maker.jobs[index].id
        guard maker.jobs[index].polls > 2 else {
            return Self.json(["job_id": id, "status": "running", "progress": NSNull()])
        }
        if let reason = maker.sliceFailure {
            return Self.json(["job_id": id, "status": "failed", "error_status": 500, "error_detail": reason])
        }
        let name = source.object.name + ".gcode.3mf"
        let file = maker.files.first { $0.name == name } ?? addFile(name, source.object, link: nil)
        return Self.json([
            "job_id": id, "status": "completed", "result": ["library_file_id": file.id, "name": source.object.name],
        ])
    }

    private func addFilesToQueue(_ entry: Entry) -> HTTPResponse {
        var added: [JSON] = [], errors: [JSON] = []
        for id in entry.json?["file_ids"] as? [Int] ?? [] {
            guard let file = maker.files.first(where: { $0.id == id }), file.name.hasSuffix(".gcode.3mf") else {
                errors.append(["file_id": id, "filename": "", "error": "Only sliced files can be added"])
                continue
            }
            let job = appendJob(file.object)
            added.append(["file_id": id, "filename": file.name, "queue_item_id": job.id])
        }
        return Self.json(["added": added, "errors": errors])
    }
}
