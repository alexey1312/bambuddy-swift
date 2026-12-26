#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import Foundation
    import SwiftUI

    #if os(Android)
        import SkipKit
    #else
        import ImageIO
        import PhotosUI
        import UniformTypeIdentifiers
    #endif

    /// Makes a JPEG file from a photo. The new file has no place and no time of the photo.
    enum ProjectPhoto {
        /// The longer side. A list shows the picture small, and the page shows it not much larger.
        static let side = 1600

        static func file(_ data: Data) -> URL? {
            guard let picture = jpeg(data) else { return nil }
            let folder = UploadBody.folder
            let file = folder.appendingPathComponent(UUID().uuidString + ".jpg")
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try picture.write(to: file)
                return file
            } catch {
                return nil
            }
        }

        #if os(Android)
            static func jpeg(_ data: Data) -> Data? {
                UIImage(data: data)?.jpegData(compressionQuality: 0.85)
            }
        #else
            static func jpeg(_ data: Data) -> Data? {
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                ]
                let result = NSMutableData()
                guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                      let target = CGImageDestinationCreateWithData(
                          result, UTType.jpeg.identifier as CFString, 1, nil,
                      )
                else { return nil }
                let quality = [kCGImageDestinationLossyCompressionQuality: 0.85]
                CGImageDestinationAddImage(target, image, quality as CFDictionary)
                return CGImageDestinationFinalize(target) ? result as Data : nil
            }
        #endif
    }

    /// The choice of a photo for a project.
    struct ProjectPhotoPicker: ViewModifier {
        let project: Int
        let store: ProjectTransferStore
        @Binding var picks: Bool
        #if os(Android)
            @State var url: URL?
            @State var name: String?
            @State var kind: String?
        #else
            @State var photo: PhotosPickerItem?
        #endif

        func send(_ file: URL?) {
            store.send(file.map { .setPicture($0, project: project) } ?? .pictureUnreadable)
        }

        #if os(Android)
            func body(content: Content) -> some View {
                content
                    .withDocumentPicker(
                        isPresented: $picks, allowedContentTypes: [.image], selectedDocumentURL: $url,
                        selectedFilename: $name, selectedFileMimeType: $kind,
                    )
                    .onChange(of: url) { _, picked in
                        guard let picked else { return }
                        url = nil
                        send((try? Data(contentsOf: picked)).flatMap(ProjectPhoto.file))
                        // The package made this copy in the cache of the app.
                        try? FileManager.default.removeItem(at: picked)
                    }
            }
        #else
            func body(content: Content) -> some View {
                content
                    .photosPicker(isPresented: $picks, selection: $photo, matching: .images)
                    .onChange(of: photo) { _, picked in
                        guard let picked else { return }
                        photo = nil
                        Task {
                            let data = try? await picked.loadTransferable(type: Data.self)
                            let file = await Task.detached { data.flatMap(ProjectPhoto.file) }.value
                            send(file)
                        }
                    }
            }
        #endif
    }
#endif
