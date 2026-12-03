import Foundation
import ImageIO
import UIKit

/// Decodes gallery thumbnails and full images from an asset's current media location.
protocol ReportAssetImageDecoding {
    func thumbnail(at url: URL, pixelSize: CGFloat) -> UIImage?
    func fullImage(at url: URL) -> UIImage?
}

struct LocalReportAssetImageDecoder: ReportAssetImageDecoding {
    func thumbnail(at url: URL, pixelSize: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int(ceil(pixelSize)))
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    func fullImage(at url: URL) -> UIImage? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }
}
