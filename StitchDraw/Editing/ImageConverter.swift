import Foundation
import CoreGraphics
import ImageIO

/// Turns a photo into a chart: scales it to the requested number of stitches and
/// reduces it to a limited palette (median cut followed by a few k-means passes).
enum ImageConverter {
    struct RGB {
        var r: Double
        var g: Double
        var b: Double
    }

    /// Decodes image data (JPEG, PNG, HEIC, …) honouring EXIF orientation.
    static func cgImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func makePattern(from image: CGImage, columns: Int, colorCount: Int, craft: Craft, cellAspect: Double) -> Pattern? {
        let cols = Pattern.clampDimension(columns)
        let ratio = Double(image.height) / Double(max(image.width, 1))
        // Rows are taller or shorter than columns depending on the cell aspect ratio.
        let rows = Pattern.clampDimension(Int((Double(cols) * ratio * cellAspect).rounded()))
        guard let pixels = samplePixels(of: image, width: cols, height: rows) else { return nil }

        let (centers, assignment) = quantize(pixels, colorCount: colorCount)
        var palette: [PaletteEntry] = []
        for (i, c) in centers.enumerated() {
            let symbol = i < Pattern.symbolCandidates.count ? Pattern.symbolCandidates[i] : "?"
            palette.append(PaletteEntry(
                name: "Kleur \(i + 1)",
                color: RGBAColor(red: c.r / 255, green: c.g / 255, blue: c.b / 255),
                symbol: symbol
            ))
        }
        var pattern = Pattern(craft: craft, width: cols, height: rows, palette: palette)
        pattern.cellAspect = cellAspect
        pattern.colors = assignment
        return pattern
    }

    /// Average color per cell. The image is first drawn at 4× the target size and
    /// then box-averaged, which gives much cleaner results than direct downscaling.
    static func samplePixels(of image: CGImage, width: Int, height: Int) -> [RGB]? {
        let factor = 4
        let w = width * factor
        let h = height * factor
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = buffer.withUnsafeMutableBytes { raw in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            // Transparent parts become white.
            context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: w, height: h))
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }

        var result = [RGB](repeating: RGB(r: 0, g: 0, b: 0), count: width * height)
        let samples = Double(factor * factor)
        for y in 0..<height {
            for x in 0..<width {
                var r = 0.0, g = 0.0, b = 0.0
                for dy in 0..<factor {
                    let rowStart = (y * factor + dy) * w * 4
                    for dx in 0..<factor {
                        let i = rowStart + (x * factor + dx) * 4
                        r += Double(buffer[i])
                        g += Double(buffer[i + 1])
                        b += Double(buffer[i + 2])
                    }
                }
                result[y * width + x] = RGB(r: r / samples, g: g / samples, b: b / samples)
            }
        }
        return result
    }

    static func quantize(_ pixels: [RGB], colorCount: Int) -> (centers: [RGB], assignment: [Int]) {
        guard !pixels.isEmpty else { return ([], []) }
        let k = max(1, min(colorCount, pixels.count))

        // 1. Median cut for good starting colors.
        var boxes: [[Int]] = [Array(pixels.indices)]
        while boxes.count < k {
            var bestBox = -1
            var bestRange = 0.0
            var bestChannel = 0
            for (bi, box) in boxes.enumerated() where box.count > 1 {
                let (range, channel) = largestRange(of: box, in: pixels)
                if range > bestRange {
                    bestRange = range
                    bestBox = bi
                    bestChannel = channel
                }
            }
            guard bestBox >= 0 else { break }
            let sorted = boxes[bestBox].sorted {
                channel(pixels[$0], bestChannel) < channel(pixels[$1], bestChannel)
            }
            let mid = sorted.count / 2
            boxes[bestBox] = Array(sorted[..<mid])
            boxes.append(Array(sorted[mid...]))
        }
        var centers = boxes.map { mean(of: $0, in: pixels) }

        // 2. Refine with k-means.
        var assignment = Array(repeating: 0, count: pixels.count)
        for _ in 0..<6 {
            for (i, p) in pixels.enumerated() {
                assignment[i] = nearest(p, in: centers)
            }
            var sums = Array(repeating: RGB(r: 0, g: 0, b: 0), count: centers.count)
            var counts = Array(repeating: 0, count: centers.count)
            for (i, p) in pixels.enumerated() {
                let c = assignment[i]
                sums[c].r += p.r
                sums[c].g += p.g
                sums[c].b += p.b
                counts[c] += 1
            }
            for c in centers.indices where counts[c] > 0 {
                let n = Double(counts[c])
                centers[c] = RGB(r: sums[c].r / n, g: sums[c].g / n, b: sums[c].b / n)
            }
        }
        for (i, p) in pixels.enumerated() {
            assignment[i] = nearest(p, in: centers)
        }

        // 3. Drop unused colors and order the palette by usage (most used first).
        var counts = Array(repeating: 0, count: centers.count)
        for a in assignment { counts[a] += 1 }
        let order = centers.indices.filter { counts[$0] > 0 }.sorted { counts[$0] > counts[$1] }
        var mapping = Array(repeating: 0, count: centers.count)
        for (newIndex, oldIndex) in order.enumerated() {
            mapping[oldIndex] = newIndex
        }
        return (order.map { centers[$0] }, assignment.map { mapping[$0] })
    }

    private static func channel(_ p: RGB, _ c: Int) -> Double {
        switch c {
        case 0: return p.r
        case 1: return p.g
        default: return p.b
        }
    }

    private static func largestRange(of box: [Int], in pixels: [RGB]) -> (Double, Int) {
        var minR = 255.0, maxR = 0.0, minG = 255.0, maxG = 0.0, minB = 255.0, maxB = 0.0
        for i in box {
            let p = pixels[i]
            minR = min(minR, p.r); maxR = max(maxR, p.r)
            minG = min(minG, p.g); maxG = max(maxG, p.g)
            minB = min(minB, p.b); maxB = max(maxB, p.b)
        }
        let ranges = [maxR - minR, maxG - minG, maxB - minB]
        var best = 0
        for c in 1..<3 where ranges[c] > ranges[best] { best = c }
        return (ranges[best], best)
    }

    private static func mean(of box: [Int], in pixels: [RGB]) -> RGB {
        guard !box.isEmpty else { return RGB(r: 0, g: 0, b: 0) }
        var r = 0.0, g = 0.0, b = 0.0
        for i in box {
            r += pixels[i].r
            g += pixels[i].g
            b += pixels[i].b
        }
        let n = Double(box.count)
        return RGB(r: r / n, g: g / n, b: b / n)
    }

    /// Weighted RGB distance; green is weighted more because the eye is most sensitive to it.
    private static func nearest(_ p: RGB, in centers: [RGB]) -> Int {
        var best = 0
        var bestDistance = Double.greatestFiniteMagnitude
        for (i, c) in centers.enumerated() {
            let dr = p.r - c.r, dg = p.g - c.g, db = p.b - c.b
            let d = 2 * dr * dr + 4 * dg * dg + 3 * db * db
            if d < bestDistance {
                bestDistance = d
                best = i
            }
        }
        return best
    }
}
