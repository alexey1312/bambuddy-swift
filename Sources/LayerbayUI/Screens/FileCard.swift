#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    struct FileCard: View {
        let file: StoredFile
        let images: ImageLibrary
        let isSelected: Bool

        var body: some View {
            VStack(alignment: .leading, spacing: Space.small) {
                PrintPicture(file.hasImage ? .file(file.id) : nil, images: images, size: 116)
                    .frame(maxWidth: .infinity)
                Text(file.title).role(.label).lines(2)
                if file.isSliced {
                    HStack(spacing: Space.tiny) {
                        IconView(.check).role(.small, .accent)
                        Text(file.seconds.map { Words.duration(seconds: $0) } ?? L("Sliced"))
                            .role(.small, .muted).lines(1)
                    }
                    .accessibilityLabel(Text(Words.list(
                        L("Sliced"), file.seconds.map { Words.duration(seconds: $0) },
                    )))
                } else {
                    Text(Words.list(file.kind, L("Not sliced"))).role(.small, .muted).lines(1)
                }
            }
            .card(padding: Space.medium)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.card).selectionStroke(isSelected)
            }
            .spokenAsOne()
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }

    /// The actions for a file without its page: a long press on the card, or a click with the right button.
    struct FileMenu: View {
        let file: StoredFile
        let store: LibraryStore

        var state: LibraryState {
            store.state
        }

        var body: some View {
            if file.isSliced {
                Button(L("Print")) { store.send(.requestFileQueue(file.id)) }
                    .disabled(state.printers.isEmpty)
            } else if file.canSlice {
                Button(L("Slice")) { store.send(.sliceFile(file.id)) }
            }
            // The server does not own a file on an external disk.
            if !file.isExternal {
                Button(L("Rename")) { store.send(.requestRename(file.id)) }
                    .disabled(state.renaming != nil)
                Button(L("Move to the trash"), role: .destructive) { store.send(.requestFileRemoval(file.id)) }
                    .disabled(state.isRemoving)
            }
        }
    }

    #if os(iOS) || os(macOS)
        /// The questions about the files of the library. They are on the main view, not on the page:
        /// a fold makes the page again and would close them, and on an iPad the page of a file takes the list away.
        struct FileQuestions: View {
            let store: LibraryStore

            var body: some View {
                if let file = store.state.file(store.state.removing) {
                    Color.clear.modifier(RemovalDialog(file: file, store: store)).id(file.id)
                }
                Color.clear.modifier(RenameDialog(store: store))
            }
        }
    #endif

    /// The new name of a file of the library.
    struct RenameDialog: ViewModifier {
        let store: LibraryStore

        var state: LibraryState {
            store.state
        }

        func body(content: Content) -> some View {
            content
                .alert(
                    L("New name"),
                    isPresented: question(state.rename != nil) { store.send(.cancelRename) },
                ) {
                    TextField(L("Name"), text: Binding(
                        get: { state.rename?.name ?? "" }, set: { store.send(.setName($0)) },
                    ))
                    Button(L("Rename")) { store.send(.confirmRename) }.disabled(state.newFilename == nil)
                    Button(L("Cancel"), role: .cancel) { store.send(.cancelRename) }
                }
        }
    }

    /// The question before a file goes to the trash.
    struct RemovalDialog: ViewModifier {
        let file: StoredFile
        let store: LibraryStore

        var asks: Bool {
            store.state.asksRemoval && store.state.removing == file.id
        }

        func body(content: Content) -> some View {
            #if os(Android)
                content.confirmationDialog(
                    title, isPresented: question(asks) { store.send(.cancelRemoval) }, titleVisibility: .visible,
                ) { buttons } message: { message }
            #else
                // A dialog on an iPad points at its view, and this view is far from the card.
                content.alert(title, isPresented: question(asks) { store.send(.cancelRemoval) }) {
                    buttons
                } message: { message }
            #endif
        }

        var title: String {
            L("Move “%1” to the trash?", file.title)
        }

        @ViewBuilder var buttons: some View {
            Button(L("Move to the trash"), role: .destructive) { store.send(.confirmRemoval) }
            Button(L("Cancel"), role: .cancel) { store.send(.cancelRemoval) }
        }

        var message: some View {
            Text(L("You can restore the file in Bambuddy."))
        }
    }
#endif
