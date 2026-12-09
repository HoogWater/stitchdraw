import Foundation
import CoreGraphics
import ImageIO
import CoreImage
import Vision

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

    /// How a picture is turned into a chart.
    struct Options: Equatable {
        enum Cleanup: String, CaseIterable, Identifiable {
            case off, light, strong
            var id: String { rawValue }
            var title: String {
                switch self {
                case .off: return "Uit"
                case .light: return "Licht"
                case .strong: return "Sterk"
                }
            }
        }

        var columns = 60
        var colorCount = 8
        /// Use these colors (for example the yarns you have) instead of choosing new ones.
        var fixedPalette: [PaletteEntry]?
        /// Choose `colorCount` colors from this yarn line instead of inventing colors.
        var yarnPalette: [PaletteEntry]?
        /// -0.5 … 0.5
        var brightness = 0.0
        /// 0.5 … 2
        var contrast = 1.0
        /// 0 … 2
        var saturation = 1.0
        var cleanup = Cleanup.off
    }

    static func makePattern(from image: CGImage, options: Options, craft: Craft, cellAspect: Double) -> Pattern? {
        let cols = Pattern.clampDimension(options.columns)
        let ratio = Double(image.height) / Double(max(image.width, 1))
        // Rows are taller or shorter than columns depending on the cell aspect ratio.
        let rows = Pattern.clampDimension(Int((Double(cols) * ratio * cellAspect).rounded()))
        guard let sampled = samplePixels(of: image, width: cols, height: rows) else { return nil }

        // Transparent cells (for example after removing the background) stay empty.
        let opaque = sampled.indices.filter { sampled[$0].coverage >= 0.5 }
        guard !opaque.isEmpty else { return nil }
        let pixels = opaque.map { adjust(sampled[$0].color, options) }

        let palette: [PaletteEntry]
        let assignment: [Int]
        if let fixed = options.fixedPalette, !fixed.isEmpty {
            let centers = fixed.map { RGB(r: $0.color.red * 255, g: $0.color.green * 255, b: $0.color.blue * 255) }
            palette = fixed
            assignment = pixels.map { nearest($0, in: centers) }
        } else if let yarn = options.yarnPalette, !yarn.isEmpty {
            // Find the best colors first, then take the nearest yarn color for each,
            // and finally assign every cell to the nearest of the chosen yarns.
            let yarnColors = yarn.map { RGB(r: $0.color.red * 255, g: $0.color.green * 255, b: $0.color.blue * 255) }
            let (centers, _) = quantize(pixels, colorCount: options.colorCount)
            var chosen: [Int] = []
            for c in centers {
                let n = nearest(c, in: yarnColors)
                if !chosen.contains(n) { chosen.append(n) }
            }
            let chosenColors = chosen.map { yarnColors[$0] }
            let raw = pixels.map { nearest($0, in: chosenColors) }
            // Order by usage, most used first, and drop yarns that ended up unused.
            var counts = Array(repeating: 0, count: chosen.count)
            for a in raw { counts[a] += 1 }
            let order = chosen.indices.filter { counts[$0] > 0 }.sorted { counts[$0] > counts[$1] }
            var mapping = Array(repeating: 0, count: chosen.count)
            for (newIndex, oldIndex) in order.enumerated() { mapping[oldIndex] = newIndex }
            palette = order.enumerated().map { i, old in
                var entry = yarn[chosen[old]]
                entry.id = UUID()
                entry.symbol = i < Pattern.symbolCandidates.count ? Pattern.symbolCandidates[i] : "?"
                return entry
            }
            assignment = raw.map { mapping[$0] }
        } else {
            let (centers, quantized) = quantize(pixels, colorCount: options.colorCount)
            palette = centers.enumerated().map { i, c in
                PaletteEntry(
                    name: "Kleur \(i + 1)",
                    color: RGBAColor(red: c.r / 255, green: c.g / 255, blue: c.b / 255),
                    symbol: i < Pattern.symbolCandidates.count ? Pattern.symbolCandidates[i] : "?"
                )
            }
            assignment = quantized
        }

        var cells = Array(repeating: Pattern.emptyCell, count: cols * rows)
        for (n, i) in opaque.enumerated() {
            cells[i] = assignment[n]
        }
        switch options.cleanup {
        case .off: break
        case .light: removeStrayCells(&cells, width: cols, height: rows, maxSameNeighbours: 0)
        case .strong: removeStrayCells(&cells, width: cols, height: rows, maxSameNeighbours: 1)
        }

        var pattern = Pattern(craft: craft, width: cols, height: rows, palette: palette)
        pattern.cellAspect = cellAspect
        pattern.colors = cells
        return pattern
    }

    /// Brightness, contrast and saturation, applied to a 0…255 color.
    private static func adjust(_ p: RGB, _ options: Options) -> RGB {
        guard options.brightness != 0 || options.contrast != 1 || options.saturation != 1 else { return p }
        func clamp(_ v: Double) -> Double { min(max(v, 0), 255) }
        let gray = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b
        func tone(_ v: Double) -> Double {
            let saturated = gray + (v - gray) * options.saturation
            return clamp((saturated - 127.5) * options.contrast + 127.5 + options.brightness * 255)
        }
        return RGB(r: tone(p.r), g: tone(p.g), b: tone(p.b))
    }

    /// Replaces cells that have at most `maxSameNeighbours` equal cells among their 8
    /// neighbours by the most common neighbouring color, so single stray stitches disappear.
    static func removeStrayCells(_ cells: inout [Int], width: Int, height: Int, maxSameNeighbours: Int) {
        let source = cells
        for y in 0..<height {
            for x in 0..<width {
                let c = source[y * width + x]
                var same = 0
                var tally: [Int: Int] = [:]
                for dy in -1...1 {
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < width, ny < height else { continue }
                        let n = source[ny * width + nx]
                        if n == c { same += 1 } else { tally[n, default: 0] += 1 }
                    }
                }
                guard same <= maxSameNeighbours,
                      let best = tally.max(by: { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) })
                else { continue }
                cells[y * width + x] = best.key
            }
        }
    }

    struct Sample {
        var color: RGB
        /// 0 (fully transparent) … 1 (opaque).
        var coverage: Double
    }

    /// Average color and coverage per cell. The image is first drawn at 4× the target
    /// size and then box-averaged, which gives much cleaner results than direct downscaling.
    static func samplePixels(of image: CGImage, width: Int, height: Int) -> [Sample]? {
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
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }

        var result = [Sample](repeating: Sample(color: RGB(r: 0, g: 0, b: 0), coverage: 0), count: width * height)
        let samples = Double(factor * factor)
        for y in 0..<height {
            for x in 0..<width {
                // Colors are premultiplied by alpha, so dividing by the summed alpha
                // gives the average color of the visible part.
                var r = 0.0, g = 0.0, b = 0.0, a = 0.0
                for dy in 0..<factor {
                    let rowStart = (y * factor + dy) * w * 4
                    for dx in 0..<factor {
                        let i = rowStart + (x * factor + dx) * 4
                        r += Double(buffer[i])
                        g += Double(buffer[i + 1])
                        b += Double(buffer[i + 2])
                        a += Double(buffer[i + 3])
                    }
                }
                let color = a > 0
                    ? RGB(r: min(r / a * 255, 255), g: min(g / a * 255, 255), b: min(b / a * 255, 255))
                    : RGB(r: 255, g: 255, b: 255)
                result[y * width + x] = Sample(color: color, coverage: a / (255 * samples))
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

    // MARK: Background removal

    enum BackgroundError: Error {
        case noSubject
        case failed
    }

    /// Cuts out the main subject(s) of a photo (Vision), cropped to the subject, with a
    /// transparent background.
    static func removeBackground(from image: CGImage) throws -> CGImage {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
            throw BackgroundError.noSubject
        }
        let buffer = try observation.generateMaskedImage(
            ofInstances: observation.allInstances,
            from: handler,
            croppedToInstancesExtent: true
        )
        let masked = CIImage(cvPixelBuffer: buffer)
        guard let result = CIContext().createCGImage(masked, from: masked.extent) else {
            throw BackgroundError.failed
        }
        return result
    }
}
