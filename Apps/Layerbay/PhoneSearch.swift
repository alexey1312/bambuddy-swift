import AppIntents
import BambuddyAPI
import BambuddyCore
import CoreSpotlight

#if os(iOS)
    /// The printers and the models in the search of the phone. The index stays on the device.
    private enum SearchIndex {
        static var index: CSSearchableIndex {
            CSSearchableIndex(name: "Layerbay")
        }

        /// The new list replaces the old one, so a removed item goes away too.
        static func replace<Item: IndexedEntity>(_ items: [Item]) async throws {
            try await index.deleteAppEntities(ofType: Item.self)
            if !items.isEmpty {
                try await index.indexAppEntities(items)
            }
        }
    }

    @MainActor
    enum PhoneSearch {
        /// A new file does not need the search at once.
        private static let modelPause: TimeInterval = 30 * 60
        private static let modelLimit = 500

        private static var printers: [Printer]?
        private static var modelTime: Date?
        private static var isEmpty = false
        private static var last: Task<Void, Never>?

        /// nil deletes the items: the next server uses the same numbers.
        static func show(_ snapshots: [PrinterSnapshot]?, _ services: AppServices) {
            guard let snapshots else {
                guard !isEmpty else { return }
                (isEmpty, printers, modelTime) = (true, nil, nil)
                run {
                    try await SearchIndex.replace([PrinterEntity]())
                    try await SearchIndex.replace([ModelFileEntity]())
                }
                return
            }
            isEmpty = false
            let new = snapshots.map(\.printer).sorted { $0.id < $1.id }
            if new != printers {
                printers = new
                let entities = IntentHost.entities(snapshots)
                run { try await SearchIndex.replace(entities) }
            }
            if modelTime.map({ Date().timeIntervalSince($0) > modelPause }) ?? true {
                modelTime = Date()
                run {
                    // Without an answer, the old items stay.
                    guard case let .success(files) = await VoiceQuestions.files("", services) else { return }
                    try await SearchIndex.replace(files.prefix(modelLimit).map(ModelFileEntity.init))
                }
            }
        }

        /// The system can lose its index and ask for the items again. Without an answer, the old items stay.
        static func reindexPrinters() async {
            run {
                let services = IntentHost.services
                guard services.store.load()?.isDemo == false,
                      case let .success(snapshots) = await PrinterRemote.printers(nil, services)
                else { return }
                try await SearchIndex.replace(IntentHost.entities(snapshots))
            }
            await last?.value
        }

        static func reindexModels() async {
            run {
                let services = IntentHost.services
                guard services.store.load()?.isDemo == false,
                      case let .success(files) = await VoiceQuestions.files("", services)
                else { return }
                try await SearchIndex.replace(files.prefix(modelLimit).map(ModelFileEntity.init))
            }
            await last?.value
        }

        /// One change after the other: a late list must not come back after a sign-out.
        private static func run(_ work: @escaping @Sendable () async throws -> Void) {
            last = Task { [last] in
                await last?.value
                try? await work()
            }
        }
    }

    @available(iOS 27.0, *)
    extension PrinterQuery: IndexedEntityQuery {
        func reindexEntities(for _: [Int], indexDescription _: CSSearchableIndexDescription) async throws {
            await PhoneSearch.reindexPrinters()
        }

        func reindexAllEntities(indexDescription _: CSSearchableIndexDescription) async throws {
            await PhoneSearch.reindexPrinters()
        }
    }

    @available(iOS 27.0, *)
    extension ModelFileQuery: IndexedEntityQuery {
        func reindexEntities(for _: [Int], indexDescription _: CSSearchableIndexDescription) async throws {
            await PhoneSearch.reindexModels()
        }

        func reindexAllEntities(indexDescription _: CSSearchableIndexDescription) async throws {
            await PhoneSearch.reindexModels()
        }
    }
#endif
