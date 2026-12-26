import Foundation

/// What the server knows about the firmware of a printer.
public struct FirmwareInfo: Codable, Equatable, Sendable {
    public var current: String?
    /// nil when the check is off, or when the server did not get the version.
    public var latest: String?
    /// The notes of the newest version, from Bambu Lab in English.
    public var notes: String?

    public init(current: String? = nil, latest: String? = nil, notes: String? = nil) {
        self.current = current
        self.latest = latest
        self.notes = notes
    }

    /// Compares the parts as numbers: "01.10" is newer than "01.09". nil when a text is not a version.
    public static func isNewer(_ version: String, than old: String) -> Bool? {
        let (new, old) = (parts(version), parts(old))
        guard let new, let old else { return nil }
        for index in 0 ..< max(new.count, old.count) {
            let (left, right) = (index < new.count ? new[index] : 0, index < old.count ? old[index] : 0)
            if left != right {
                return left > right
            }
        }
        return false
    }

    private static func parts(_ version: String) -> [Int]? {
        let texts = version.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = texts.compactMap { Int($0) }
        return numbers.count == texts.count ? numbers : nil
    }
}

struct FirmwarePayload: Decodable {
    let info: FirmwareInfo

    init(from decoder: any Decoder) throws {
        let source = try LenientContainer(decoder)
        func text(_ key: String) -> String? {
            let value = source.string(key)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return value?.isEmpty == false ? value : nil
        }
        info = FirmwareInfo(
            current: text("current_version"), latest: text("latest_version"), notes: text("release_notes"),
        )
    }
}

public extension BambuddyClient {
    /// The server asks Bambu Lab, so the first answer can be slow.
    func firmware(of printer: Int) async throws -> FirmwareInfo {
        var request = try request("GET", "firmware/updates/\(printer)")
        request.isSlow = true
        return try await decode(FirmwarePayload.self, from: exchange(request).body).info
    }

    /// The owner of the server can switch the check off. nil when the server does not say it.
    func checksFirmware() async throws -> Bool? {
        try await get("settings/", as: SettingsPayload.self).checksFirmware
    }
}
