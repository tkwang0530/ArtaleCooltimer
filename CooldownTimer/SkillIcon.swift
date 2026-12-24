import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

enum SkillIconImport {
    enum ImportError: Error {
        case invalidImage
    }

    static func thumbnailData(from url: URL) throws -> Data {
        let opened = url.startAccessingSecurityScopedResource()
    static func isValidBackupIcon(_ data: Data, maxBytes: Int) -> Bool {
        guard !data.isEmpty, data.count <= maxBytes,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source) as String?,
              [UTType.png.identifier, UTType.jpeg.identifier].contains(type),
              CGImageSourceGetCount(source) == 1,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int, (1...256).contains(width),
              let height = props[kCGImagePropertyPixelHeight] as? Int, (1...256).contains(height) else { return false }
        return CGImageSourceGetStatus(source) == .statusComplete &&
            CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) != nil
    }

        defer { if opened { url.stopAccessingSecurityScopedResource() } }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 96
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ImportError.invalidImage
        }

        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw ImportError.invalidImage
        }
        CGImageDestinationAddImage(destination, thumbnail, nil)
        guard CGImageDestinationFinalize(destination) else { throw ImportError.invalidImage }
        return data as Data
    }
}

struct SkillIcon: View, Equatable {
    let data: Data
    let size: CGFloat
    var cornerRadius: CGFloat = 4

    var body: some View {
        Group {
            if let icon = NSImage(data: data) {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }
}
