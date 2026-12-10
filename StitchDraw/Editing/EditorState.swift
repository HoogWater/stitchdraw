import SwiftUI
import Observation

enum Tool: String, CaseIterable, Identifiable {
    case select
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
        case .select: return "Selecteren (kopiëren, plakken, spiegelen)"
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

    /// Longer explanation shown when hovering over the tool button.
    var helpText: String {
        switch self {
        case .select:
            return "Selecteren: sleep over het patroon om een deel te selecteren. Daarna kun je het verplaatsen, knippen, kopiëren, plakken, spiegelen of draaien (⌘X, ⌘C, ⌘V)."
        case .pencil:
            return "Potlood: klik of sleep om hokjes in de gekozen kleur te kleuren."
        case .eraser:
            return "Gum: klik of sleep om hokjes leeg te maken (kleur én steeksymbool)."
        case .fill:
            return "Vullen: kleurt een heel aaneengesloten vlak van dezelfde kleur in één keer."
        case .line:
            return "Lijn: sleep van begin- naar eindpunt voor een rechte lijn."
        case .rectangle:
            return "Rechthoek: sleep van hoek tot hoek voor de rand van een rechthoek."
        case .filledRectangle:
            return "Gevulde rechthoek: sleep van hoek tot hoek voor een volledig gekleurde rechthoek."
        case .eyedropper:
            return "Pipet: klik op een hokje om die kleur te kiezen; daarna ga je verder met het potlood."
        case .stitch:
            return "Steeksymbool: plaatst het gekozen steeksymbool (bijv. vaste of stokje) in de hokjes waar je klikt of sleept."
        case .pan:
            return "Verschuiven: sleep om door het patroon te bewegen zonder te tekenen."
        }
    }

    var systemImage: String {
        switch self {
        case .select: return "rectangle.dashed"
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

    /// Selected cells (select tool).
    var selection: GridRect?
    /// The cell under the pointer (or the finger while drawing), shown in the side panel.
    var hoverCell: GridPoint?
    /// Pasted piece that has not been placed yet.
    var floating: FloatingClip?

    /// Preview of the pattern while a stroke is in progress.
    private(set) var draft: Pattern?
    private var stroke: Stroke?
    private var ignoreUntilRelease = false
    private var selectDrag: SelectDrag?

    private enum SelectDrag {
        case selecting(start: GridPoint)
        case moving(start: GridPoint, origin: GridPoint)
    }

    private struct Stroke {
        var start: GridPoint
        var last: GridPoint
        var base: Pattern
    }

    var isStroking: Bool { stroke != nil || selectDrag != nil }

    /// Size of the visible canvas area, kept up to date by the canvas view.
    var viewportSize: CGSize = .zero
    /// Whether the pattern has been fitted to the window once (on opening).
    var didInitialFit = false

    /// Space around the grid: the canvas padding plus the row/column number margins.
    static let canvasChrome: CGFloat = 2 * 24 + 2 * 30

    /// Zooms so the whole pattern fits in the visible canvas area.
    func zoomToFit(_ pattern: Pattern) {
        guard viewportSize.width > Self.canvasChrome, viewportSize.height > Self.canvasChrome else { return }
        let availableWidth = viewportSize.width - Self.canvasChrome
        let availableHeight = viewportSize.height - Self.canvasChrome
        let aspect = CGFloat(max(0.2, pattern.cellAspect))
        let byWidth = availableWidth / CGFloat(max(pattern.width, 1))
        let byHeight = availableHeight * aspect / CGFloat(max(pattern.height, 1))
        // Small patterns don't need to become huge.
        let fitted = min(byWidth, byHeight, 40).rounded(.down)
        cellWidth = min(max(fitted, Self.minCellWidth), Self.maxCellWidth)
    }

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

    /// Called for every drag update over the grid. Returns a pattern to store right away
    /// when the drag placed a floating piece (by starting outside it).
    @discardableResult
    func dragChanged(to point: GridPoint, pattern: Pattern) -> Pattern? {
        guard !ignoreUntilRelease else { return nil }
        if tool == .select {
            return selectDragChanged(to: point, pattern: pattern)
        }

        guard var current = stroke else {
            beginStroke(at: point, pattern: pattern)
            return nil
        }
        guard point != current.last else { return nil }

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
        case .fill, .eyedropper, .pan, .select:
            break
        }
        current.last = point
        stroke = current
        return nil
    }

    /// Select tool: drag to select, drag a floating piece to move it, and drag
    /// outside a floating piece to place it and start a new selection.
    private func selectDragChanged(to point: GridPoint, pattern: Pattern) -> Pattern? {
        switch selectDrag {
        case .selecting(let start):
            selection = GridRect(from: start, to: point)
            return nil
        case .moving(let start, let origin):
            guard let piece = floating else { return nil }
            let x = origin.x + point.x - start.x
            let y = origin.y + point.y - start.y
            // Keep at least one cell of the piece on the grid.
            floating?.origin = GridPoint(
                x: min(max(x, 1 - piece.clip.width), pattern.width - 1),
                y: min(max(y, 1 - piece.clip.height), pattern.height - 1)
            )
            return nil
        case nil:
            if let piece = floating {
                if piece.rect.contains(point) {
                    selectDrag = .moving(start: point, origin: piece.origin)
                    return nil
                }
                floating = nil
                selectDrag = .selecting(start: point)
                selection = GridRect(from: point, to: point)
                return pattern.placing(piece)
            }
            // Dragging inside the selection picks it up to move it.
            if let rect = selection?.clamped(width: pattern.width, height: pattern.height),
               rect.contains(point),
               let clip = pattern.clip(in: rect) {
                floating = FloatingClip(clip: clip, origin: rect.origin, liftedFrom: rect)
                selection = nil
                selectDrag = .moving(start: point, origin: rect.origin)
                return nil
            }
            selectDrag = .selecting(start: point)
            selection = GridRect(from: point, to: point)
            return nil
        }
    }

    /// Finishes the stroke and returns the new pattern if anything changed.
    func dragEnded() -> Pattern? {
        defer {
            stroke = nil
            draft = nil
            selectDrag = nil
            ignoreUntilRelease = false
        }
        guard let current = stroke, let result = draft, result != current.base else { return nil }
        return result
    }

    /// Cancels the stroke, e.g. when a pinch-to-zoom starts. With `waitForRelease`
    /// the rest of the current touch is ignored until the fingers are lifted.
    func cancelStroke(waitForRelease: Bool) {
        stroke = nil
        selectDrag = nil
        draft = nil
        ignoreUntilRelease = waitForRelease
    }

    private func beginStroke(at point: GridPoint, pattern: Pattern) {
        switch tool {
        case .pan, .select:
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
            case .eyedropper, .pan, .select:
                break
            }
        }
    }
}
