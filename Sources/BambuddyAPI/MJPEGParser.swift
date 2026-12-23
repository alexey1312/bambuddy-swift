import Foundation

/// Finds the JPEG images in a byte stream by their start and end markers.
///
/// The parser ignores the multipart headers: the camera proxies of different printers write them differently.
public struct MJPEGParser: Sendable {
    /// A larger image is damaged data. The parser drops it and looks for the next one.
    static let limit = 8 << 20

    private var image: [UInt8] = []
    private var previous: UInt8 = 0
    private var isInside = false

    public init() {}

    public mutating func append(_ byte: UInt8) -> Data? {
        defer { previous = byte }
        if !isInside {
            if previous == 0xFF, byte == 0xD8 {
                isInside = true
                image = [0xFF, 0xD8]
            }
            return nil
        }
        image.append(byte)
        if previous == 0xFF, byte == 0xD9 {
            isInside = false
            defer { image = [] }
            return Data(image)
        }
        if image.count > Self.limit {
            isInside = false
            image = []
        }
        return nil
    }
}
