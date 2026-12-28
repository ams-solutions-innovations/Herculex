// The exercise pictures are drawn on white. On a coloured card the white
// around the figure has to go, without punching holes in the figure.
import Foundation

enum ArtLogic {
    /// Makes the near-white that touches the edge of a premultiplied RGBA
    /// buffer transparent.
    static func clearBackground(_ pixels: inout [UInt8], width: Int, height: Int) {
        guard width > 0, height > 0, pixels.count >= width * height * 4 else { return }
        var seen = [Bool](repeating: false, count: width * height)
        var open: [Int] = []
        func visit(_ x: Int, _ y: Int) {
            guard x >= 0, y >= 0, x < width, y < height else { return }
            let index = y * width + x
            guard !seen[index] else { return }
            seen[index] = true
            let at = index * 4
            if min(pixels[at], pixels[at + 1], pixels[at + 2]) >= 236 { open.append(index) }
        }
        for x in 0..<width { visit(x, 0); visit(x, height - 1) }
        for y in 0..<height { visit(0, y); visit(width - 1, y) }
        while let index = open.popLast() {
            for channel in 0..<4 { pixels[index * 4 + channel] = 0 }
            let x = index % width, y = index / width
            visit(x - 1, y); visit(x + 1, y); visit(x, y - 1); visit(x, y + 1)
        }
    }
}
