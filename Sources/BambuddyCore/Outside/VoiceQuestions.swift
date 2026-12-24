import BambuddyAPI
import Foundation

/// The questions and orders for Siri that are not about one running print. No order here starts a print.
public enum VoiceQuestions {
    public enum Failure: Error, Equatable, Sendable {
        case noSession, noAnswer
        case noFile, noPrinter
        /// Several printers can take the file, or none can.
        case unclearPrinter
        case notFitting(file: String, printer: String)
        case refused(String)
    }

    public struct Staged: Equatable, Sendable {
        public var file: String
        public var printer: String
    }

    /// The filament that agrees with the words of the person.
    public struct Stock: Equatable, Sendable {
        public var spools: [Spool]

        public init(spools: [Spool]) {
            self.spools = spools
        }

        public var grams: Double {
            spools.map(\.remainingGrams).reduce(0, +)
        }
    }

    public struct Found: Equatable, Sendable {
        /// The newest print is the first.
        public var prints: [ArchivedPrint]
        /// The app looked only at the newest prints, and there are more.
        public var isPartial: Bool

        public init(prints: [ArchivedPrint], isPartial: Bool) {
            self.prints = prints
            self.isPartial = isPartial
        }
    }

    // MARK: Files

    /// The files that a printer can print. An empty text gives the newest files.
    public static func files(_ text: String = "", _ services: AppServices) async -> Result<[StoredFile], Failure> {
        await read(services) { try await $0.files() }.map { files in
            let words = SearchText.clean(text).split(whereSeparator: \.isWhitespace)
            return files.filter { file in
                let title = SearchText.clean(file.title)
                return file.isSliced && words.allSatisfy { title.contains($0) }
            }
        }
    }

    /// Puts a file in the queue. It waits there until a person starts it in the app.
    public static func stage(
        file id: Int, printer wanted: Int?, _ services: AppServices,
    ) async -> Result<Staged, Failure> {
        let content = await read(services) { client in
            async let files = client.files()
            async let printers = client.printers()
            return try await (files: files, printers: printers)
        }
        switch content {
        case let .failure(failure): return .failure(failure)
        case let .success(content):
            guard let file = content.files.first(where: { $0.id == id && $0.isSliced }) else {
                return .failure(.noFile)
            }
            let printer: Printer
            switch select(wanted, for: file, content.printers) {
            case let .failure(failure): return .failure(failure)
            case let .success(selected): printer = selected
            }
            return await read(services) { client in
                try await client.stage(file: file.id, printer: printer.id)
                return Staged(file: file.title, printer: printer.name)
            }
        }
    }

    private static func select(
        _ wanted: Int?, for file: StoredFile, _ printers: [Printer],
    ) -> Result<Printer, Failure> {
        if let wanted {
            guard let printer = printers.first(where: { $0.id == wanted }) else { return .failure(.noPrinter) }
            guard file.fits(printer) != false else {
                return .failure(.notFitting(file: file.title, printer: printer.name))
            }
            return .success(printer)
        }
        let known = printers.filter { file.fits($0) == true }
        let possible = known.isEmpty ? printers.filter { file.fits($0) != false } : known
        guard possible.count == 1 else { return .failure(.unclearPrinter) }
        return .success(possible[0])
    }

    // MARK: Filament and history

    /// "blue PETG" gives the blue PETG spools. Other words can be a brand or the name of a color.
    public static func stock(_ text: String, _ services: AppServices) async -> Result<Stock, Failure> {
        let filter = SearchText.filter(text)
        return await read(services) { try await $0.spools() }.map { spools in
            Stock(spools: spools.filter { !$0.isArchived && filter.matches($0) })
        }
    }

    public static func prints(
        _ text: String, now: Date = Date(), _ services: AppServices,
    ) async -> Result<Found, Failure> {
        let filter = SearchText.filter(text)
        return await read(services) { client in
            let limit = ArchiveState.scanPage
            let prints = try await client.archive(limit: limit, offset: 0)
            return Found(
                prints: prints.filter { $0.result != .printing && filter.matches($0, now: now) },
                isPartial: prints.count == limit,
            )
        }
    }

    private static func read<Value: Sendable>(
        _ services: AppServices, _ work: @Sendable (BambuddyClient) async throws -> Value,
    ) async -> Result<Value, Failure> {
        guard let session = services.store.load(), session.credential != nil else { return .failure(.noSession) }
        do {
            return try await .success(work(services.client(for: session)))
        } catch let APIError.rejected(_, message) {
            return .failure(message.map(Failure.refused) ?? .noAnswer)
        } catch {
            return .failure(.noAnswer)
        }
    }
}

extension StoredFile {
    /// nil when the file or the printer names no model.
    func fits(_ printer: Printer) -> Bool? {
        guard let wanted = printerModel, let model = printer.model else { return nil }
        return ImportState.modelKey(wanted) == ImportState.modelKey(model)
    }
}

extension SearchFilter {
    /// A spool has a material, a color and names. The other conditions are about prints.
    func matches(_ spool: Spool) -> Bool {
        let names = SearchText.clean(
            [spool.brand, spool.colorName, spool.subtype, spool.material].compactMap(\.self).joined(separator: " "),
        )
        return conditions.allSatisfy { condition in
            switch condition {
            case let .material(name):
                spool.material.uppercased().split { !$0.isLetter && !$0.isNumber }.contains { $0 == name }
            case let .color(family): spool.color.map(family.matches) ?? false
            case let .word(word): names.contains(word)
            case .shorter, .longer, .result, .favorite, .days: true
            }
        }
    }
}
