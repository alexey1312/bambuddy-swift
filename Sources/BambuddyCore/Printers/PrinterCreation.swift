import BambuddyAPI

/// The check and the creation of a printer on the server.
extension PrinterSetupModel {
    static func isHost(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let isName = parts.allSatisfy { part in
            !part.isEmpty && part.first != "-" && part.last != "-"
                && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
        // A text with digits only must be a complete address.
        let isNumber = text.allSatisfy { $0.isNumber || $0 == "." }
        return isName && (!isNumber || parts.count == 4 && parts.allSatisfy { UInt8($0) != nil })
    }

    static func add(
        _ printer: NewPrinter, _ worker: BambuddyClient, isUncertain: Bool, _ onCreate: () -> Void,
    ) async -> PrinterSetupResult {
        do {
            if let known = try await find(printer, worker) {
                return isUncertain ? .added(id: known.id, warnings: []) : .known(id: known.id)
            }
            let check = try await worker.check(printer)
            switch check.problem {
            case .noAnswer: return .problem(.noAnswer)
            case .wrongCode: return .problem(.wrongCode)
            case .unclear: return .problem(.unclear)
            case nil:
                // A stop can come until this line. After it, the server can have the printer.
                try Task.checkCancellation()
                onCreate()
                return await create(printer, worker, check.warnings)
            }
        } catch APIError.rejected(400 ..< 500, _) {
            return .problem(.refused)
        } catch {
            return .failed(APIError(error))
        }
    }

    private static func create(
        _ printer: NewPrinter, _ worker: BambuddyClient, _ warnings: [PrinterCheck.Warning],
    ) async -> PrinterSetupResult {
        do {
            return try await .added(id: worker.create(printer), warnings: warnings)
        } catch APIError.rejected(400, _) {
            // A second person can add the same printer at the same time.
            return await (try? find(printer, worker)).map { .known(id: $0.id) } ?? .problem(.unclear)
        } catch APIError.rejected(401 ..< 500, _) {
            return .problem(.refused)
        } catch APIError.unauthorized {
            return .failed(.unauthorized)
        } catch APIError.forbidden {
            return .failed(.forbidden)
        } catch {
            // The answer is lost, so only the list of the server tells if the printer is there.
            do {
                return try await find(printer, worker).map { .added(id: $0.id, warnings: warnings) }
                    ?? .problem(.uncertain)
            } catch {
                return .problem(.uncertain)
            }
        }
    }

    private static func find(_ printer: NewPrinter, _ worker: BambuddyClient) async throws -> KnownPrinter? {
        try await worker.knownPrinters().first { $0.serial == printer.serial }
    }
}
