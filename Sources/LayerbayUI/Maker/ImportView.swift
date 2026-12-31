#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The way of one model: link, card, library, slicer, queue. The share extension shows the same view.
    public struct ImportView: View {
        let store: ImportStore
        let images: ImageLibrary
        /// nil in the share extension: it does not print.
        let start: PrintStartStore?
        /// nil in the share extension: it has no memory for a large file.
        let layers: LayersStore?
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        public init(
            store: ImportStore, images: ImageLibrary, start: PrintStartStore? = nil, layers: LayersStore? = nil,
        ) {
            self.layers = layers
            self.store = store
            self.images = images
            self.start = start
        }

        var state: ImportState {
            store.state
        }

        public var body: some View {
            Group {
                if state.signIn == nil, state.step == .saved, let form = state.slice {
                    SliceView(form: form, store: store, images: images)
                } else {
                    steps
                }
            }
            .background(Color.app(.base))
            #if os(macOS)
                .frame(width: 480).frame(minHeight: 480, idealHeight: 680)
            #endif
                .modifier(ImportPrint(start: start, images: images))
                .showsLayers(layers, .importer)
        }

        var steps: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.large) {
                    if let form = state.signIn {
                        CloudSignInView(form: form, isExposed: state.isExposed, store: store)
                    } else {
                        if let error = state.error {
                            Banner(text: error.message, tone: .danger) { store.send(.dismissError) }
                        }
                        switch state.step {
                        case .link: linkStep
                        case .card: cardStep
                        case .saved: SavedModelView(store: store, images: images)
                        }
                        PillButton(title: state.step == .saved ? L("Done") : L("Cancel"), kind: .normal) {
                            store.send(.close)
                        }
                    }
                }
                .padding(Space.huge)
                .readable(520)
                .animation(reduceMotion ? nil : .snappy(duration: Motion.change), value: state.step)
            }
        }

        // MARK: Link

        @ViewBuilder var linkStep: some View {
            Text(L("Save a model")).role(.screen).accessibilityAddTraits(.isHeader)
            if state.isBusy {
                VStack(spacing: Space.medium) {
                    PrintingVase(height: 180)
                    Text(L("Your server reads the model…")).role(.detail, .muted)
                }
                .frame(maxWidth: .infinity)
            } else {
                InputField(
                    L("Link of MakerWorld"), text: state.text, prompt: "https://makerworld.com/models/…", kind: .url,
                    onSubmit: { store.send(.resolve) }, onChange: { store.send(.setLink($0)) },
                )
                PillButton(title: L("Show the model")) { store.send(.resolve) }
                    .disabled(state.text.isEmpty)
                if !state.recent.isEmpty {
                    VStack(alignment: .leading, spacing: Space.small) {
                        Text(L("Last saved")).role(.label).accessibilityAddTraits(.isHeader)
                        ForEach(state.recent) { item in
                            HStack(spacing: Space.medium) {
                                PrintPicture(.file(item.id), images: images, size: 44)
                                Text(item.name).role(.detail).lines(2)
                                Spacer(minLength: 0)
                                if let date = item.date {
                                    Text(Words.day(date)).role(.small, .muted)
                                }
                            }
                            .spokenAsOne()
                        }
                    }
                }
            }
        }

        // MARK: Card

        @ViewBuilder var cardStep: some View {
            if let card = state.card {
                PrintPicture(
                    (state.selectedPlate?.image ?? card.image).map { .model($0) }, images: images, size: 240,
                )
                .frame(maxWidth: .infinity)
                .padding(Space.regular)
                .background(Color.app(.group))
                .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(card.name ?? L("Model %1", String(card.link.model))).role(.value)
                        .accessibilityAddTraits(.isHeader)
                    if let author = card.author {
                        Text(L("By %1", author)).role(.detail, .muted)
                    }
                    if let license = card.license {
                        Text(L("Licence: %1", license)).role(.small, .muted)
                    }
                }
                if !card.libraryFiles.isEmpty {
                    Banner(text: L("Your library has a file from this model."), tone: .active)
                }
                if card.plates.count > 1 {
                    VStack(alignment: .leading, spacing: Space.small) {
                        Text(L("Print profile")).role(.label).accessibilityAddTraits(.isHeader)
                        ForEach(card.plates) { plate in
                            PlateRow(plate: plate, isSelected: plate.id == state.plate, fits: state.fits(plate)) {
                                store.send(.selectPlate(plate.id))
                            }
                        }
                    }
                }
                if let plate = state.selectedPlate {
                    PlateFacts(plate: plate)
                    if state.fits(plate) == false {
                        Banner(text: L("This profile is for a different printer. Slice the model again for yours."))
                    }
                }
                PillButton(title: L("Save to Bambuddy"), icon: .save, isBusy: state.isBusy) { store.send(.save) }
                    .disabled(state.isBusy)
                if !state.stopsWhenSaved {
                    PillButton(title: L("Open in the browser"), icon: .outside, kind: .normal) {
                        store.send(.openInBrowser)
                    }
                }
            }
        }
    }

    /// The screen before a print, above the import.
    struct ImportPrint: ViewModifier {
        let start: PrintStartStore?
        let images: ImageLibrary

        func body(content: Content) -> some View {
            if let start {
                content.startsPrints(start, .importer, images: images)
            } else {
                content
            }
        }
    }

    struct PlateRow: View {
        let plate: ModelPlate
        let isSelected: Bool
        let fits: Bool?
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack(spacing: Space.medium) {
                    VStack(alignment: .leading, spacing: Space.tiny) {
                        Text(plate.name ?? L("Profile %1", String(plate.id))).role(.label)
                            .multilineTextAlignment(.leading)
                        Text(Words.list(
                            plate.seconds.map { Words.duration(seconds: $0) }, plate.grams.map { Words.grams($0) },
                            fits == true ? L("Fits your printer") : plate.printers.first,
                        ))
                        .role(.small, .muted)
                    }
                    Spacer(minLength: 0)
                    if isSelected {
                        IconView(.check).role(.heading, .accent)
                    }
                }
                .padding(Space.medium)
                .frame(minHeight: Target.height)
                .background(Color.app(isSelected ? .tint : .group))
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium))
            }
            .pressable()
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    struct PlateFacts: View {
        let plate: ModelPlate

        var body: some View {
            VStack(spacing: 0) {
                if let seconds = plate.seconds {
                    FactRow(name: L("Print time"), value: Words.duration(seconds: seconds))
                }
                if let grams = plate.grams {
                    FactRow(name: L("Weight"), value: Words.grams(grams))
                }
                if let height = plate.layerHeight {
                    FactRow(name: L("Layer height"), value: L("%1 mm", Words.number(height)))
                }
                if plate.count > 1 {
                    FactRow(name: L("Plates"), value: String(plate.count))
                }
                if !plate.printers.isEmpty {
                    FactRow(name: L("Printer"), value: plate.printers.joined(separator: ", "))
                }
                ForEach(0 ..< plate.filaments.count, id: \.self) { index in
                    let filament = plate.filaments[index]
                    HStack(spacing: Space.medium) {
                        SpoolRing(color: filament.color, part: 0.8, size: 32)
                        Text(filament.material ?? L("Filament")).role(.detail)
                        Spacer(minLength: 0)
                        if let grams = filament.grams {
                            Text(Words.grams(grams)).role(.detail).steadyDigits()
                        }
                    }
                    .padding(.vertical, Space.small)
                    .spokenAsOne()
                }
            }
        }
    }

    // MARK: Bambu Cloud

    struct CloudSignInView: View {
        let form: CloudForm
        let isExposed: Bool
        let store: ImportStore

        var body: some View {
            Text(L("Sign in to Bambu Cloud")).role(.screen).accessibilityAddTraits(.isHeader)
            Text(reason).role(.body, .muted)
            if isExposed {
                Banner(text: L("This address has no encryption. Other people on the network can read your password."))
            }
            if let error = form.error {
                Banner(text: error.message, tone: .danger)
            }
            if let method = form.method {
                Text(
                    method == .email
                        ? L("Bambu Lab sent a code to %1.", form.email)
                        : L("Enter the code of your authenticator app."),
                )
                .role(.detail)
                InputField(L("Code"), text: form.code, kind: .code, onSubmit: submit) { store.send(.setCode($0)) }
            } else {
                InputField(L("Email of your Bambu Lab account"), text: form.email, kind: .email, onSubmit: submit) {
                    store.send(.setEmail($0))
                }
                InputField(L("Password"), text: form.password, kind: .secret, onSubmit: submit) {
                    store.send(.setPassword($0))
                }
            }
            PillButton(title: L("Sign in"), isBusy: form.isBusy, action: submit).disabled(!form.canContinue)
            PillButton(title: L("Back to the model"), kind: .normal) { store.send(.cancelSignIn) }
        }

        var reason: String {
            form.reason == .expired
                ? L("The sign-in of your server to Bambu Cloud ended. MakerWorld gives files only with a sign-in.")
                : L("MakerWorld gives files only with a sign-in to Bambu Cloud. Your server keeps it, not this app.")
        }

        func submit() {
            store.send(.signIn)
        }
    }

    // MARK: Library

    struct SavedModelView: View {
        let store: ImportStore
        let images: ImageLibrary

        var state: ImportState {
            store.state
        }

        var body: some View {
            if let file = state.file {
                PrintPicture(.file(file.id), images: images, part: 1, size: 200)
                    .frame(maxWidth: .infinity)
                    .padding(Space.regular)
                    .background(Color.app(.group))
                    .clipShape(RoundedRectangle(cornerRadius: Radius.large))
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(
                        state.isInQueue ? L("In the queue") : state.job?.phase == .completed && state.sliced != nil
                            ? L("Sliced") : state.isFromLibrary
                            ? L("File of your library") : L("Saved in your library"),
                    )
                    .role(.value).accessibilityAddTraits(.isHeader)
                    Text(file.name).role(.detail, .muted)
                }
                if file.wasThere {
                    Text(L("The library already had this file, so the server did not download it again."))
                        .role(.detail)
                }
                if state.seconds != nil || state.grams != nil {
                    VStack(spacing: 0) {
                        if let seconds = state.seconds {
                            FactRow(name: L("Print time"), value: Words.duration(seconds: seconds))
                        }
                        if let grams = state.grams {
                            FactRow(name: L("Weight"), value: Words.grams(grams))
                        }
                    }
                }
                next
                if state.sliced != nil, !state.stopsWhenSaved {
                    PillButton(title: L("Show in the library"), kind: .normal) { store.send(.showInLibrary) }
                }
            }
        }

        @ViewBuilder var next: some View {
            if state.stopsWhenSaved {
                Text(L("Open Layerbay to slice the model or to print it.")).role(.detail, .muted)
            } else if state.isInQueue {
                Banner(text: L("Clear the plate before the print starts."), tone: .active)
            } else if state.isSlicing {
                VStack(spacing: Space.medium) {
                    PrintingVase(height: 150)
                    Text(L("The server slices the model…")).role(.detail, .muted)
                    Text(L("You can close this screen. The app shows the result when it is ready."))
                        .role(.small, .muted).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            } else {
                if state.sliced != nil {
                    if state.hasIgnoredProfiles {
                        Banner(text: L("The slicer used the settings of the file, not your changes."))
                    }
                    AdaptiveRow(spacing: Space.small) {
                        if LayersScreen.isAvailable {
                            PillButton(title: L("View layers"), icon: .layers, kind: .normal) {
                                store.send(.openLayers)
                            }
                        }
                        PillButton(title: L("Print"), icon: .play, isBusy: state.isBusy) {
                            store.send(.addToQueue)
                        }
                    }
                } else if state.hasSlicer == true {
                    PillButton(title: L("Slice"), icon: .slice, isBusy: state.isBusy) { store.send(.slice) }
                        .disabled(state.isBusy)
                } else if state.hasSlicer == false {
                    Text(L("This file has no print data. Slice it in Bambu Studio, or set up a slicer in Bambuddy."))
                        .role(.detail, .muted)
                }
                #if os(macOS)
                    PillButton(title: L("Open in Bambu Studio"), icon: .outside, kind: .normal) {
                        store.send(.openInStudio)
                    }
                #endif
            }
        }
    }
#endif
