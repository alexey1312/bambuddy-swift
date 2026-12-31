import BambuddyAPI
import Foundation
import ReflexKit

/// The complete way of a model: link, card, library, slicer, queue. The app and the share extension use it.
public final class ImportModel: ScreenModel<ImportState, ImportAction, ImportMessage> {
    static let jobInterval = 2.0

    private let client: BambuddyClient
    private let clock: any AppClock
    private let open: OpenURL
    /// The library can have a new file after an import or a slice.
    var onClose: (@MainActor () -> Void)?
    var onPrint: (@MainActor (PrintJob) -> Void)?
    var onLayers: (@MainActor (LayersFile) -> Void)?

    public init(client: BambuddyClient, clock: any AppClock, stopsWhenSaved: Bool = false, open: @escaping OpenURL) {
        self.client = client
        self.clock = clock
        self.open = open
        super.init(initialState: ImportState(isExposed: client.address.isExposed, stopsWhenSaved: stopsWhenSaved))
    }

    override public func update(_ state: inout ImportState, _ event: Event) -> Effect<ImportMessage> {
        switch event {
        case let .action(action): act(&state, action)
        case let .message(message): handle(&state, message)
        }
    }

    // MARK: Actions

    private func act(_ state: inout ImportState, _ action: ImportAction) -> Effect<ImportMessage> {
        switch action {
        case let .setLink(text):
            state.text = text
            state.error = nil
        case .resolve: return resolve(&state)
        case let .selectPlate(id):
            guard !state.isBusy, state.card?.plates.contains(where: { $0.id == id }) == true else { return .none }
            state.plate = id
        case .save: return save(&state)
        case .openInBrowser:
            guard var link = state.link else { return .none }
            link.profile = state.plate ?? link.profile
            guard let url = link.url else { return .none }
            return .run { [open] _ in open(url) }
        case .dismissError: state.error = nil
        case .loadRecent: return handle(&state, .loadRecent)
        case .close: return .merge(close(&state), .run { [weak self] _ in self?.onClose?() })
        case .setEmail, .setPassword, .setCode, .signIn, .cancelSignIn: return actOnSignIn(&state, action)
        case .setFileSettings, .setSetting, .setSupports, .setOnlyFromPlate, .resetSetting:
            state.slice?.change(action)
        case .slice, .selectPreset, .selectFilament, .selectSlicePlate, .confirmSlice, .cancelSlice,
             .addToQueue, .openLayers, .openInStudio:
            return actOnFile(&state, action)
        }
        return .none
    }

    private func resolve(_ state: inout ImportState) -> Effect<ImportMessage> {
        guard !state.isBusy else { return .none }
        switch ModelLink.find(in: state.text) {
        case .failure(.notAModel): state.error = UserError(.notAModel)
        case .failure(.chineseSite): state.error = UserError(.chineseSite)
        case let .success(link):
            state.error = nil
            state.link = link
            state.isBusy = true
            return .run(id: "main") { [client] send in
                async let access = try? client.cloudAccess()
                let card = await attempt { try await client.resolve(link) }
                await send(.access(access))
                send(.card(card))
            }
        }
        return .none
    }

    private func save(_ state: inout ImportState) -> Effect<ImportMessage> {
        guard state.step == .card, !state.isBusy, let card = state.card else { return .none }
        state.error = nil
        if let access = state.access, !access.canDownload {
            state.signIn = CloudForm(reason: access.isExpired ? .expired : .missing)
            return .none
        }
        state.isBusy = true
        let link = ModelLink(model: card.link.model, profile: state.plate)
        return .run(id: "main") { [client] send in
            await send(.saved(attempt { try await client.importModel(link) }))
        }
    }

    private func close(_ state: inout ImportState) -> Effect<ImportMessage> {
        var next = ImportState(isExposed: state.isExposed)
        next.recent = state.recent
        next.hasLoadedRecent = state.hasLoadedRecent
        next.printerModels = state.printerModels
        state = next
        return .merge(
            .cancel("main"),
            .cancel("cloud"),
            .cancel("job"),
            .cancel("presets"),
            .cancel("plates"),
            .cancel("colors"),
            .cancel("values"),
            .cancel("slicer"),
        )
    }

    private func actOnSignIn(_ state: inout ImportState, _ action: ImportAction) -> Effect<ImportMessage> {
        guard var form = state.signIn else { return .none }
        switch action {
        case let .setEmail(text): form.email = text
        case let .setPassword(text): form.password = text
        case let .setCode(text): form.code = text
        case .cancelSignIn:
            state.signIn = nil
            return .cancel("cloud")
        case .signIn:
            guard form.canContinue else { return .none }
            form.isBusy = true
            form.error = nil
            let email = form.email.trimmingCharacters(in: .whitespaces)
            let (password, code, ticket, isCode) = (form.password, form.code, form.ticket, form.method != nil)
            state.signIn = form
            return .run(id: "cloud") { [client] send in
                await send(.signedIn(attempt {
                    if isCode {
                        try await client.verifyCloudCode(code, email: email, ticket: ticket)
                    } else {
                        try await client.signInToCloud(email: email, password: password)
                    }
                }))
            }
        default: break
        }
        state.signIn = form
        return .none
    }

    private func actOnFile(_ state: inout ImportState, _ action: ImportAction) -> Effect<ImportMessage> {
        guard let file = state.file else { return .none }
        switch action {
        case .slice:
            guard state.hasSlicer == true, !state.isBusy, !state.isSlicing, state.sliced == nil else { return .none }
            state.error = nil
            state.slice = SliceForm(hasFileSettings: file.name.lowercased().hasSuffix(".3mf"))
            return .merge(
                .run(id: "presets") { [client] send in
                    async let details = try? client.file(file.id)
                    let presets = await attempt { try await client.slicePresets() }
                    await send(.presets(presets, details))
                },
                .run(id: "plates") { [client] send in
                    let facts = await (try? client.project(.file(file.id))) ?? ProjectFacts()
                    send(.slicePlates(facts.plates, changes: facts.changes))
                },
            )
        case let .selectFilament(color, id):
            guard let preset = state.slice?.options(.filament).first(where: { $0.id == id }),
                  state.slice?.colors.contains(where: { $0.id == color }) == true
            else { return .none }
            state.slice?.filaments[color] = preset
        case let .selectSlicePlate(id):
            guard state.slice?.plate != id, state.slice?.plates.contains(where: { $0.id == id }) == true else {
                return .none
            }
            state.slice?.plate = id
            return readColors(&state, file)
        case let .selectPreset(kind, id): return select(&state, kind, id)
        case .cancelSlice:
            state.slice = nil
            return .merge(.cancel("presets"), .cancel("plates"), .cancel("colors"), .cancel("values"))
        case .confirmSlice: return startSlice(&state, file)
        case .addToQueue:
            guard let sliced = state.sliced, !state.isBusy, !state.isInQueue else { return .none }
            state.error = nil
            let job = PrintJob(
                origin: .importer, source: .file(sliced.id), name: FileName.title(sliced.name),
                model: state.slicedModel,
            )
            return .run { [weak self] _ in self?.onPrint?(job) }
        case .openLayers:
            guard let sliced = state.sliced else { return .none }
            let file = LayersFile(origin: .importer, source: .file(sliced.id), name: FileName.title(sliced.name))
            return .run { [weak self] _ in self?.onLayers?(file) }
        case .openInStudio:
            state.error = nil
            return .run(id: "studio") { [client] send in
                await send(.studio(attempt { try await client.slicerLink(file) }))
            }
        default: break
        }
        return .none
    }

    private func select(
        _ state: inout ImportState, _ kind: ImportState.PresetKind, _ id: String,
    ) -> Effect<ImportMessage> {
        guard var form = state.slice,
              let preset = form.options(kind).first(where: { $0.id == id }) else { return .none }
        let old = form.process
        switch kind {
        case .process: form.process = preset
        case .filament: form.filaments = Dictionary(uniqueKeysWithValues: form.colors.map { ($0.id, preset) })
        case .printer:
            form.printer = preset
            // A preset for a different printer is not correct any more.
            form.process = SliceForm.choose(form.options(.process), state.selectedPlate?.layerHeight.map { "\($0)" })
            form.fillFilaments(state.selectedPlate)
            form.usesFileSettings = form.hasFileSettings && form.fitsFile == true
        }
        guard form.process != old else {
            state.slice = form
            return .none
        }
        // The changes belong to the old profile.
        form.settings = SliceSettings()
        form.processValues = nil
        form.isReadingValues = form.process != nil
        state.slice = form
        guard let process = form.process else { return .cancel("values") }
        return .run(id: "values") { [client] send in
            await send(.processValues(try? client.processValues(process)))
        }
    }

    private func startSlice(_ state: inout ImportState, _ file: LibraryFile) -> Effect<ImportMessage> {
        guard let form = state.slice, let printer = form.printer, let process = form.process,
              form.canSlice
        else { return .none }
        state.slice = nil
        state.isBusy = true
        state.asksForProfiles = !form.usesFileSettings
        state.hasIgnoredProfiles = false
        // "Bambu Lab A1 0.4 nozzle" is the model with the nozzle.
        state.slicedModel = printer.name.components(separatedBy: " 0.").first
        let order = SliceOrder(
            printer: printer, process: process, filaments: form.colors.compactMap { form.filaments[$0.id] },
            colors: form.colors.map(\.color), plate: form.plate, usesFileSettings: form.usesFileSettings,
            overrides: form.overrides,
        )
        return .merge(.cancel("values"), .run(id: "job") { [client] send in
            await send(.job(attempt { try await client.slice(file.id, order) }))
        })
    }

    // MARK: Answers

    private func handle(_ state: inout ImportState, _ message: ImportMessage) -> Effect<ImportMessage> {
        switch message {
        case let .open(link):
            // The work for the last model must not end on the card of this one.
            let end = close(&state)
            state.isOpen = true
            state.text = link?.url?.absoluteString ?? ""
            return link == nil ? end : .merge(end, resolve(&state))
        case let .openText(text):
            let end = close(&state)
            state.isOpen = true
            state.text = text
            return .merge(end, resolve(&state))
        case let .openFile(file):
            let end = close(&state)
            state.isOpen = true
            state.isFromLibrary = true
            return .merge(end, saved(&state, .success(file)))
        case .loadRecent:
            return .run(id: "recent") { [client] send in
                await send(.recent(attempt { try await client.recentImports() }))
            }
        case let .printers(printers): state.printerModels = printers.compactMap(\.model)
        case let .recent(result):
            // The list is an addition to the section: its error shows nothing.
            state.hasLoadedRecent = true
            state.recent = (try? result.get()) ?? state.recent
        case let .access(access): state.access = access ?? state.access
        case let .card(result):
            state.isBusy = false
            switch result {
            case let .success(card):
                state.card = card
                state.plate = card.firstChoice
                state.step = .card
            case let .failure(error): state.error = Self.problem(error)
            }
        case let .saved(result): return saved(&state, result)
        case let .slicer(hasSlicer): state.hasSlicer = hasSlicer
        case let .signedIn(result): return signedIn(&state, result)
        case let .presets(result, details): return fill(&state, result, details)
        case let .processValues(values):
            state.slice?.finishReading(values)
        case let .slicePlates(plates, changes):
            guard let file = state.file, state.slice != nil else { return .none }
            state.slice?.fileValues = changes
            state.slice?.plates = plates
            state.slice?.plate = plates.first?.id ?? 1
            return readColors(&state, file)
        case let .sliceColors(colors):
            let plate = state.selectedPlate
            state.slice?.isReadingColors = false
            state.slice?.setColors(colors ?? [], plate)
        case let .job(result): return follow(&state, result)
        case .queued:
            state.isInQueue = true
            state.successes += 1
        case let .studio(.success(url)):
            guard let link = Self.studioLink(url) else { return .none }
            return .run { [open] _ in open(link) }
        case let .studio(.failure(error)): state.error = UserError(error)
        }
        return .none
    }

    private func saved(
        _ state: inout ImportState, _ result: Result<LibraryFile, APIError>,
    ) -> Effect<ImportMessage> {
        state.isBusy = false
        switch result {
        case let .success(file):
            state.file = file
            state.step = .saved
            state.successes += 1
            state.sliced = file.isSliced ? file : nil
            guard !state.stopsWhenSaved else { return .none }
            return .merge(
                .run(id: "slicer") { [client] send in
                    await send(.slicer((try? client.hasSlicer()) ?? false))
                },
                handle(&state, .loadRecent),
            )
        case .failure(.cloudSignIn):
            // The status can be older than the end of the sign-in.
            let isMissing = state.access?.canDownload != true && state.access?.isExpired != true
            state.access = CloudAccess(canDownload: false, isExpired: !isMissing)
            state.signIn = CloudForm(reason: isMissing ? .missing : .expired)
        case let .failure(error): state.error = Self.problem(error)
        }
        return .none
    }

    private func signedIn(
        _ state: inout ImportState, _ result: Result<CloudSignIn, APIError>,
    ) -> Effect<ImportMessage> {
        guard var form = state.signIn else { return .none }
        form.isBusy = false
        switch result {
        case .success(.done):
            // The person selects "Save" again: one action makes one import.
            state.signIn = nil
            state.access = CloudAccess(canDownload: true)
            return .none
        case let .success(.needsCode(method, ticket)):
            form.method = method
            form.ticket = ticket
            form.password = ""
        case let .success(.refused(reason)):
            form.error = UserError(.cloudRefused, reason: reason)
            form.code = ""
        case .success(.captcha): form.error = UserError(.captcha)
        case let .failure(error): form.error = Self.problem(error)
        }
        state.signIn = form
        return .none
    }

    private func fill(
        _ state: inout ImportState, _ result: Result<SlicePresets, APIError>, _ details: StoredFile?,
    ) -> Effect<ImportMessage> {
        guard var form = state.slice else { return .none }
        switch result {
        case let .failure(error):
            state.slice = nil
            state.error = UserError(error)
        case let .success(presets):
            let selected = form.start(presets, details, state.selectedPlate, own: state.printerModels.sorted())
            state.slice = form
            if let selected {
                return select(&state, .printer, selected.id)
            }
        }
        return .none
    }

    /// Reads the filaments of the project for the selected plate.
    private func readColors(_ state: inout ImportState, _ file: LibraryFile) -> Effect<ImportMessage> {
        guard let form = state.slice else { return .none }
        state.slice?.isReadingColors = true
        let plate = form.plates.isEmpty ? nil : form.plate
        return .run(id: "colors") { [client] send in
            let colors = await attempt {
                try await client.filaments(of: .file(file.id), plate: plate, isWholeProject: true)
            }
            guard !Task.isCancelled else { return }
            send(.sliceColors(try? colors.get()))
        }
    }

    private func follow(
        _ state: inout ImportState, _ result: Result<SliceJob, APIError>,
    ) -> Effect<ImportMessage> {
        state.isBusy = false
        switch result {
        case let .failure(error):
            state.job = nil
            state.error = UserError(error)
        case let .success(job):
            state.job = job
            switch job.phase {
            case .completed:
                state.sliced = job.file
                state.hasIgnoredProfiles = state.asksForProfiles && job.usedFileSettings
                if job.file == nil {
                    state.error = UserError(.badAnswer)
                }
            case .failed: state.error = UserError(.slicing, reason: job.reason)
            case .waiting, .running:
                return .run(id: "job") { [client, clock] send in
                    while await (try? clock.sleep(Self.jobInterval)) != nil {
                        let next = await attempt { try await client.sliceJob(job.id) }
                        // A short gap in the network does not end the job on the server.
                        if case .failure(.unreachable) = next { continue }
                        send(.job(next))
                        return
                    }
                }
            }
        }
        return .none
    }
}

extension ImportModel {
    fileprivate static func problem(_ error: APIError) -> UserError {
        switch error {
        case .rejected(404, _): UserError(.noModel)
        case let .rejected(403, message): UserError(.modelRefused, reason: message)
        case .rejected(502, _): UserError(.makerWorld)
        default: UserError(error)
        }
    }

    /// The link format of Bambu Studio on the Mac.
    static func studioLink(_ url: URL) -> URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.")
        return url.absoluteString.addingPercentEncoding(withAllowedCharacters: allowed)
            .flatMap { URL(string: "bambustudioopen://\($0)") }
    }
}
