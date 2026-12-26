import Foundation

private struct PlugAction: Encodable {
    let action: String
}

/// The requests for the statistics, the spools and the care of a printer.
public extension BambuddyClient {
    /// All runs since this day. The days follow the time zone.
    func runs(since date: Date, calendar: Calendar) async throws -> [PrintRun] {
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        let text = [day.year ?? 0, day.month ?? 0, day.day ?? 0]
            .map { $0 < 10 ? "0\($0)" : String($0) }.joined(separator: "-")
        return try await list("archives/slim", ["date_from": text, "tz": calendar.timeZone.identifier])
    }

    func addSpool(_ change: SpoolChange) async throws -> Spool {
        try await decode(Spool.self, from: call("POST", "inventory/spools", body: change))
    }

    func changeSpool(_ id: Int, _ change: SpoolChange) async throws -> Spool {
        try await decode(Spool.self, from: call("PATCH", "inventory/spools/\(id)", body: change))
    }

    /// The spool stays in the archive of the server.
    func archiveSpool(_ id: Int) async throws {
        try await command("inventory/spools/\(id)/archive")
    }

    func careTasks(of printer: Int) async throws -> [CareTask] {
        try await get("maintenance/printers/\(printer)", as: CarePayload.self).tasks
    }

    func finishCareTask(_ id: Int) async throws {
        _ = try await call("POST", "maintenance/items/\(id)/perform", body: [String: String]())
    }

    /// The plug with its state; nil when the printer has none.
    func plug(of printer: Int) async throws -> SmartPlug? {
        guard var plug = try await get("smart-plugs/by-printer/\(printer)", as: SmartPlug?.self) else { return nil }
        if let status = try? await get("smart-plugs/\(plug.id)/status", as: PlugStatusPayload.self) {
            plug.isOn = status.isOn
            plug.watts = status.energy?.power
            plug.today = status.energy?.today
        }
        return plug
    }

    func setPlug(_ id: Int, isOn: Bool) async throws {
        _ = try await call("POST", "smart-plugs/\(id)/control", body: PlugAction(action: isOn ? "on" : "off"))
    }

    /// The address for a video player, which cannot send the header of the session.
    /// An account gets a token for the address. The server refuses such a token from an API key,
    /// so the app then loads the video with the header, and the address is a file in `TimelapseFile.folder`.
    func timelapseURL(print id: Int) async throws -> URL {
        let path = "archives/\(id)/timelapse"
        switch credential {
        case .none: return try url(path, [:])
        case .token:
            let token = try await decode(TokenPayload.self, from: call("POST", "auth/media-token")).token
            return try url(path, ["token": token])
        case .apiKey:
            let file = try TimelapseFile.new()
            do {
                _ = try await exchange(request("GET", path)) { try await $0.download($1, to: file) }
                return file
            } catch {
                TimelapseFile.remove(file)
                throw error
            }
        }
    }
}

/// The copy of a video for the player.
public enum TimelapseFile {
    /// Only the app writes in this folder.
    public static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("LayerbayTimelapse", isDirectory: true)
    }

    static func new() throws -> URL {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw APIError(error)
        }
        return folder.appendingPathComponent(UUID().uuidString + ".mp4")
    }

    /// Removes a copy. An address of the server stays.
    public static func remove(_ url: URL?) {
        guard let url, url.isFileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Removes also a copy that the end of the app left. Call it at the start of the app.
    public static func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }
}
