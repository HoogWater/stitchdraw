import SwiftUI
import Observation

enum Tool: String, CaseIterable, Identifiable {
    case pencil
    case eraser
    case fill
    case line
    case rectangle
    case filledRectangle
    case eyedropper
    case stitch
    case pan

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pencil: return "Potlood"
        case .eraser: return "Gum"
        case .fill: return "Vullen"
        case .line: return "Lijn"
        case .rectangle: return "Rechthoek"
        case .filledRectangle: return "Gevulde rechthoek"
        case .eyedropper: return "Pipet (kleur oppakken)"
        case .stitch: return "Steeksymbool plaatsen"
        case .pan: return "Verschuiven"
        }
    }

    var systemImage: String {
        switch self {
        case .pencil: return "pencil"
        case .eraser: return "eraser"
        case .fill: return "drop.fill"
        case .line: return "line.diagonal"
        case .rectangle: return "rectangle"
        case .filledRectangle: return "rectangle.fill"
        case .eyedropper: return "eyedropper"
        case .stitch: return "textformat"
        case .pan: return "hand.raised"
        }
    }

    /// Tools that paint with the selected palette color.
    var usesColor: Bool {
        switch self {
        case .pencil, .fill, .line, .rectangle, .filledRectangle: return true
        default: return false
        }
    }

    /// On the Mac you scroll with the trackpad/mouse wheel, so no pan tool is needed.
    static var available: [Tool] {
        #if os(macOS)
        return allCases.filter { $0 != .pan }
        #else
        return allCases
        #endif
    }
}

/// UI state of one open editor window: current tool, color, zoom and the stroke in progress.
@Observable
final class EditorState {
    static let minCellWidth: CGFloat = 4
    static let maxCellWidth: CGFloat = 80

    var tool: Tool = .pencil
    var colorIndex: Int = 1
    /// Symbol placed by the stitch tool; `nil` removes symbols.
    var stitch: StitchSymbol? = .purl
    var cellWidth: CGFloat = 22
    /// Paint mirrored around the vertical center line as well.
    var mirror = false
    var isTracking = false

    /// Preview of the pattern while a stroke is in progress.
    private(set) var draft: Pattern?
    private var stroke: Stroke?
    private var ignoreUntilRelease = false

    private struct Stroke {
        var start: GridPoint
        var last: GridPoint
        var base: Pattern
    }

    var isStroking: Bool { stroke != nil }

    func zoom(by factor: CGFloat) {
        cellWidth = min(max(cellWidth * factor, Self.minCellWidth), Self.maxCellWidth)
    }

    func selectColor(_ index: Int) {
        colorIndex = index
        if !tool.usesColor { tool = .pencil }
    }

    func clampColor(paletteCount: Int) {
        if colorIndex >= paletteCount || colorIndex < 0 {
            colorIndex = max(0, paletteCount - 1)
        }
    }

    // MARK: Strokes

    /// Called for every drag update over the grid.
    func dragChanged(to point: GridPoint, pattern: Pattern) {
        guard !ignoreUntilRelease else { return }

        guard var current = stroke else {
            beginStroke(at: point, pattern: pattern)
            return
        }
        guard point != current.last else { return }

        switch tool {
        case .pencil, .eraser, .stitch:
            var updated = draft ?? current.base
            for p in Pattern.line(from: current.last, to: point) {
                paint(p, in: &updated)
            }
            draft = updated
        case .line, .rectangle, .filledRectangle:
            var updated = current.base
            for p in shapePoints(from: current.start, to: point) {
                paint(p, in: &updated)
            }
            draft = updated
        case .fill, .eyedropper, .pan:
            break
        }
        current.last = point
        stroke = current
    }

    /// Finishes the stroke and returns the new pattern if anything changed.
    func dragEnded() -> Pattern? {
        defer {
            stroke = nil
            draft = nil
            ignoreUntilRelease = false
        }
        guard let current = stroke, let result = draft, result != current.base else { return nil }
        return result
    }

    /// Cancels the stroke, e.g. when a pinch-to-zoom starts. With `waitForRelease`
    /// the rest of the current touch is ignored until the fingers are lifted.
    func cancelStroke(waitForRelease: Bool) {
        stroke = nil
        draft = nil
        ignoreUntilRelease = waitForRelease
    }

    private func beginStroke(at point: GridPoint, pattern: Pattern) {
        switch tool {
        case .pan:
            return
        case .eyedropper:
            let picked = pattern.color(at: point)
            if picked >= 0 {
                colorIndex = picked
                tool = .pencil
            }
            ignoreUntilRelease = true
            return
        default:
            break
        }
        stroke = Stroke(start: point, last: point, base: pattern)
        var updated = pattern
        paint(point, in: &updated)
        draft = updated
    }

    private func shapePoints(from a: GridPoint, to b: GridPoint) -> [GridPoint] {
        switch tool {
        case .line: return Pattern.line(from: a, to: b)
        case .rectangle: return Pattern.rectangle(from: a, to: b, filled: false)
        case .filledRectangle: return Pattern.rectangle(from: a, to: b, filled: true)
        default: return [b]
        }
    }

    private func paint(_ point: GridPoint, in pattern: inout Pattern) {
        var targets = [point]
        if mirror {
            let mirrored = GridPoint(x: pattern.width - 1 - point.x, y: point.y)
            if mirrored != point { targets.append(mirrored) }
        }
        let hasColor = pattern.palette.indices.contains(colorIndex)
        for p in targets {
            switch tool {
            case .pencil, .line, .rectangle, .filledRectangle:
                if hasColor { pattern.setColor(colorIndex, at: p) }
            case .fill:
                if hasColor { pattern.floodFill(from: p, with: colorIndex) }
            case .eraser:
                pattern.setColor(Pattern.emptyCell, at: p)
                pattern.setStitch(Pattern.emptyCell, at: p)
            case .stitch:
                pattern.setStitch(stitch?.rawValue ?? Pattern.emptyCell, at: p)
            case .eyedropper, .pan:
                break
            }
        }
    }
}
