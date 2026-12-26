import BambuddyAPI
import Foundation
import Testing
#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The parts of a project that are files. Each test removes what it makes.
extension ContractTests {
    func checkCopies(_ client: BambuddyClient, _ id: Int) async throws {
        var screw = PartChange()
        (screw.name, screw.needed, screw.acquired) = ("Screw", 4, 2)
        _ = try await client.addPart(screw, toProject: id)
        let template = try await client.makeTemplate(fromProject: id)
        let all = try await client.projects()
        #expect(all.first { $0.id == template.id }?.isTemplate == true)
        #expect(all.first { $0.id == id }?.isTemplate == false)
        let copy = try await client.addProject(fromTemplate: template.id)
        #expect(copy.id != id && copy.status == .active)
        let parts = try await client.parts(ofProject: copy.id)
        #expect(!parts.isEmpty && parts.allSatisfy { $0.acquired == 0 })

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for withFiles in [true, false] {
            let name = withFiles ? "project.zip" : "project.json"
            let file = folder.appendingPathComponent(name)
            try await client.exportProject(copy.id, withFiles: withFiles, to: file)
            #expect(try ProjectFile.problem(file, name: name) == nil)
            let new = try await client.importProject(UploadBody(source: file, name: name))
            #expect(new.name == copy.name && new.id != copy.id)
            try await client.deleteProject(new.id)
        }
        let other = folder.appendingPathComponent("other.zip")
        try Data("PK".utf8).write(to: other)
        let body = try UploadBody(source: other, name: "other.zip")
        await #expect(throws: APIError.self) { _ = try await client.importProject(body) }

        try await checkPicture(client, copy.id, folder)
        try await checkFolder(client, copy.id)
        try await client.deleteProject(copy.id)
        try await client.deleteProject(template.id)
    }

    private func checkPicture(_ client: BambuddyClient, _ id: Int, _ folder: URL) async throws {
        let file = folder.appendingPathComponent("picture.jpg")
        let data = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3])
        try data.write(to: file)
        try await client.setProjectImage(id, UploadBody(source: file, name: "picture.jpg"))
        let first = try await client.project(id).image
        #expect(first != nil)
        let answer = try await client.projectImage(id)
        #expect(answer == data)
        try await client.setProjectImage(id, UploadBody(source: file, name: "picture.jpg"))
        let second = try await client.project(id).image
        #expect(second != nil && second != first)
        try await client.removeProjectImage(id)
        let last = try await client.project(id).image
        #expect(last == nil)
    }

    /// Only a folder without a project gets one, and it loses it again.
    private func checkFolder(_ client: BambuddyClient, _ id: Int) async throws {
        _ = try await client.printCounts(ofProject: id)
        guard let folder = try await client.folders().first(where: { $0.projectID == nil }) else { return }
        try await client.connectFolder(folder.id, toProject: id)
        let connected = try await client.folders().first { $0.id == folder.id }
        #expect(connected?.projectID == id)
        let own = try await client.files(ofProject: id)
        let inFolder = try await client.files(folder: folder.id)
        #expect(Set(own.map(\.id)) == Set(inFolder.map(\.id)))
        try await client.connectFolder(folder.id, toProject: nil)
        let free = try await client.folders().first { $0.id == folder.id }
        #expect(free?.projectID == nil)
    }

    /// The simulated printer calibrates for 4 seconds and then continues its print.
    func checkCalibration(_ client: BambuddyClient, _ printer: Int) async throws {
        func wait(_ condition: (PrinterStatus) -> Bool) async throws -> PrinterStatus? {
            for _ in 0 ..< 60 {
                let status = try await client.status(of: printer)
                if condition(status) {
                    return status
                }
                try await Task.sleep(for: .milliseconds(200))
            }
            return nil
        }
        await #expect(throws: APIError.self) { try await client.calibrate([], printer: printer) }
        try await client.calibrate([.bedLevel], printer: printer)
        let status = try #require(try await wait(\.isCalibrating))
        #expect(status.calibrationStep == .bedLevel)
        #expect(status.phase == .busy && status.jobName == nil)
        // The server counts the layers again after a new job.
        #expect(try await wait { $0.jobName == "Contract vase" && $0.layer == 142 && $0.totalLayers == 310 } != nil)
    }

    /// A player opens the address without a header. The address of an API key is a copy on this device.
    func checkTimelapse(_ client: BambuddyClient) async throws {
        let print = try #require(try await client.archive(limit: 10, offset: 0).first { $0.hasTimelapse })
        let url = try await client.timelapseURL(print: print.id)
        defer { TimelapseFile.remove(url) }
        #expect(try await URLSession.shared.data(from: url).0 == Data("contract video".utf8))
        guard case .apiKey = client.credential else { return }
        #expect(url.isFileURL)
    }
}
