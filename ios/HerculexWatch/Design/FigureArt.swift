// The figure from an exercise picture, without the white around it.
import SwiftUI
import UIKit

struct FigureArt: View {
    let slug: String?

    var body: some View {
        if let picture = Self.cutout(slug) {
            Image(uiImage: picture).resizable().interpolation(.high).scaledToFit()
                .accessibilityHidden(true)
        }
    }

    private static var cache: [String: UIImage] = [:]

    static func cutout(_ slug: String?) -> UIImage? {
        guard let slug = slug?.lowercased() else { return nil }
        if let known = cache[slug] { return known }
        guard let url = Bundle.main.url(forResource: slug, withExtension: "jpg", subdirectory: "ExerciseArtwork"),
              let source = UIImage(contentsOfFile: url.path)?.cgImage else { return nil }
        let width = source.width, height = source.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let made: CGImage? = pixels.withUnsafeMutableBytes { raw -> CGImage? in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            var copy = [UInt8](raw)
            ArtLogic.clearBackground(&copy, width: width, height: height)
            raw.copyBytes(from: copy)
            return context.makeImage()
        }
        guard let image = made else { return nil }
        let result = UIImage(cgImage: image)
        cache[slug] = result
        return result
    }
}
