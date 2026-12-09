import Foundation
import Observation

/// A rectangle of cells.
struct GridRect: Equatable {
    var x: Int
    var y: Int
    var width: Int
    var height: Int

    init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// The rectangle spanned by two corner cells (both included).
    init(from a: GridPoint, to b: GridPoint) {
        x = min(a.x, b.x)
        y = min(a.y, b.y)
        width = abs(a.x - b.x) + 1
        height = abs(a.y - b.y) + 1
    }

    var origin: GridPoint { GridPoint(x: x, y: y) }

    func contains(_ p: GridPoint) -> Bool {
        p.x >= x && p.y >= y && p.x < x + width && p.y < y + height
    }

    /// The part that lies inside a grid of the given size, or `nil` if nothing does.
    func clamped(width gridWidth: Int, height gridHeight: Int) -> GridRect? {
        let x0 = max(x, 0), y0 = max(y, 0)
        let x1 = min(x + width, gridWidth), y1 = min(y + height, gridHeight)
        guard x1 > x0, y1 > y0 else { return nil }
        return GridRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
}

/// A copied piece of a pattern, with its own small palette so it can be pasted
/// into any pattern (colors are matched or added on paste).
struct PatternClip: Equatable {
    var width: Int
    var height: Int
    /// Index into `palette` per cell (row-major), or `Pattern.emptyCell`.
    var colors: [Int]
    var stitches: [Int]
    var palette: [PaletteEntry]
    /// Where the piece was copied from, used to choose a paste position.
    var sourceOrigin: GridPoint?

    mutating func flipHorizontally() {
        for y in 0..<height {
            let start = y * width
            colors[start..<(start + width)].reverse()
            stitches[start..<(start + width)].reverse()
        }
        stitches = stitches.map(StitchSymbol.mirroredHorizontally)
    }

    mutating func flipVertically() {
        var newColors = colors
        var newStitches = stitches
        for y in 0..<height {
            let source = y * width
            let target = (height - 1 - y) * width
            for x in 0..<width {
                newColors[target + x] = colors[source + x]
                newStitches[target + x] = stitches[source + x]
            }
        }
        colors = newColors
        stitches = newStitches
    }

    mutating func rotateClockwise() {
        var newColors = colors
        var newStitches = stitches
        for y in 0..<height {
            for x in 0..<width {
                let newIndex = x * height + (height - 1 - y)
                newColors[newIndex] = colors[y * width + x]
                newStitches[newIndex] = stitches[y * width + x]
            }
        }
        swap(&width, &height)
        colors = newColors
        stitches = newStitches
    }
}

/// A pasted (or lifted) piece that floats above the pattern until it is placed.
struct FloatingClip: Equatable {
    var clip: PatternClip
    var origin: GridPoint
    /// When the piece was picked up from the pattern itself (to move it), the area it
    /// came from. That area shows as empty while moving and is cleared on placing.
    var liftedFrom: GridRect?

    var rect: GridRect {
        GridRect(x: origin.x, y: origin.y, width: clip.width, height: clip.height)
    }
}

/// In-app clipboard, shared by all open patterns.
@Observable
final class PatternClipboard {
    static let shared = PatternClipboard()
    var clip: PatternClip?
}

extension Pattern {
    /// Copies the cells inside `rect`. Only palette colors that are used are included.
    func clip(in rect: GridRect) -> PatternClip? {
        guard let r = rect.clamped(width: width, height: height) else { return nil }
        var mapping: [Int: Int] = [:]
        var clipPalette: [PaletteEntry] = []
        var clipColors: [Int] = []
        var clipStitches: [Int] = []
        clipColors.reserveCapacity(r.width * r.height)
        clipStitches.reserveCapacity(r.width * r.height)
        for y in r.y..<(r.y + r.height) {
            for x in r.x..<(r.x + r.width) {
                let i = y * width + x
                let c = colors[i]
                if c >= 0, c < palette.count {
                    if let mapped = mapping[c] {
                        clipColors.append(mapped)
                    } else {
                        mapping[c] = clipPalette.count
                        clipColors.append(clipPalette.count)
                        clipPalette.append(palette[c])
                    }
                } else {
                    clipColors.append(Pattern.emptyCell)
                }
                clipStitches.append(stitches[i])
            }
        }
        return PatternClip(
            width: r.width,
            height: r.height,
            colors: clipColors,
            stitches: clipStitches,
            palette: clipPalette,
            sourceOrigin: r.origin
        )
    }

    /// Empties all cells inside `rect`.
    mutating func clear(_ rect: GridRect) {
        guard let r = rect.clamped(width: width, height: height) else { return }
        for y in r.y..<(r.y + r.height) {
            for x in r.x..<(r.x + r.width) {
                colors[y * width + x] = Pattern.emptyCell
                stitches[y * width + x] = Pattern.emptyCell
            }
        }
    }

    /// Draws a clip onto the pattern with its top-left cell at `origin`. Empty cells
    /// of the clip are transparent. Colors are matched to the palette, or added to it.
    mutating func stamp(_ clip: PatternClip, at origin: GridPoint) {
        var mapping: [Int] = []
        mapping.reserveCapacity(clip.palette.count)
        for entry in clip.palette {
            if let existing = palette.firstIndex(where: { $0.color == entry.color }) {
                mapping.append(existing)
            } else {
                var added = entry
                added.id = UUID()
                if palette.contains(where: { $0.symbol == added.symbol }) {
                    added.symbol = nextFreeSymbol()
                }
                palette.append(added)
                mapping.append(palette.count - 1)
            }
        }
        for cy in 0..<clip.height {
            let y = origin.y + cy
            guard y >= 0, y < height else { continue }
            for cx in 0..<clip.width {
                let x = origin.x + cx
                guard x >= 0, x < width else { continue }
                let source = cy * clip.width + cx
                let c = clip.colors[source]
                let s = clip.stitches[source]
                guard c >= 0 || s >= 0 else { continue }
                let target = y * width + x
                colors[target] = c >= 0 && c < mapping.count ? mapping[c] : Pattern.emptyCell
                stitches[target] = s
            }
        }
    }

    func stamped(_ clip: PatternClip, at origin: GridPoint) -> Pattern {
        var copy = self
        copy.stamp(clip, at: origin)
        return copy
    }

    /// The pattern as it will be once the floating piece is placed.
    func placing(_ floating: FloatingClip) -> Pattern {
        var copy = self
        if let source = floating.liftedFrom {
            copy.clear(source)
        }
        copy.stamp(floating.clip, at: floating.origin)
        return copy
    }
}
