#if os(iOS)
    import BambuddyAPI
    import CoreNFC

    /// Reads the number of one NFC tag. The system shows its own panel.
    /// Core NFC does not support MIFARE Classic, so it does not see an original tag of a printer maker.
    @MainActor
    final class TagReader: NSObject {
        static let shared = TagReader()

        static var isAvailable: Bool {
            NFCTagReaderSession.readingAvailable
        }

        private var session: NFCTagReaderSession?
        private var onTag: (@MainActor (String) -> Void)?

        func start(_ onTag: @escaping @MainActor (String) -> Void) {
            guard Self.isAvailable, session == nil else { return }
            self.onTag = onTag
            session = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693], delegate: self, queue: .main)
            session?.alertMessage = L("Hold the top of the iPhone near the tag.")
            session?.begin()
        }

        private func finish(_ number: String?) {
            let onTag = onTag
            let session = session
            self.onTag = nil
            self.session = nil
            if let number {
                session?.alertMessage = L("The tag is read.")
                session?.invalidate()
                onTag?(number)
            } else {
                session?.invalidate()
            }
        }
    }

    extension TagReader: NFCTagReaderSessionDelegate {
        nonisolated func tagReaderSessionDidBecomeActive(_: NFCTagReaderSession) {}

        /// Also comes after a cancel and after the time of the panel.
        nonisolated func tagReaderSession(_: NFCTagReaderSession, didInvalidateWithError _: any Error) {
            Task { @MainActor in finish(nil) }
        }

        nonisolated func tagReaderSession(_: NFCTagReaderSession, didDetect tags: [NFCTag]) {
            // The number is part of the first answer of a tag, so a connection is not necessary.
            let bytes = tags.lazy.compactMap { tag -> Data? in
                switch tag {
                case let .miFare(tag): tag.identifier
                case let .iso7816(tag): tag.identifier
                case let .iso15693(tag): tag.identifier
                default: nil
                }
            }.first
            let number = bytes.flatMap { SpoolTag(bytes: $0) }?.number
            Task { @MainActor in finish(number) }
        }
    }
#endif
