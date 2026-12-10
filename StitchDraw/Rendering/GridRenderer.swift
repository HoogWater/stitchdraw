import SwiftUI

/// One or more adjacent rows or columns, as picked by clicking or dragging over their numbers.
struct GridHeader: Hashable, Identifiable {
    enum Axis: Hashable {
        case row, column
    }

    let axis: Axis
    /// First and last index (0 = top row / left column), `first <= last`.
    let first: Int
    let last: Int

    init(axis: Axis, index: Int) {
        self.init(axis: axis, from: index, to: index)
    }

    init(axis: Axis, from a: Int, to b: Int) {
        self.axis = axis
        first = min(a, b)
        last = max(a, b)
    }

    var id: Self { self }
    var count: Int { last - first + 1 }

    /// Whether all rows/columns still exist in the pattern.
    func fits(_ pattern: Pattern) -> Bool {
        last < (axis == .row ? pattern.height : pattern.width)
    }

    /// The cells of these rows or columns.
    func rect(in pattern: Pattern) -> GridRect {
        switch axis {
        case .row: return GridRect(x: 0, y: first, width: pattern.width, height: count)
        case .column: return GridRect(x: first, y: 0, width: count, height: pattern.height)
        }
    }
}

/// Geometry of a drawn chart: cell sizes, margins for row/column numbers and
/// conversion between points and cells.
struct GridLayout {
    let columns: Int
    let rows: Int
    let cellWidth: CGFloat
    let cellHeight: CGFloat
    let margin: CGFloat
    let showGridLines: Bool

    init(pattern: Pattern, cellWidth: CGFloat, showNumbers: Bool = true, showGridLines: Bool = true) {
        columns = pattern.width
        rows = pattern.height
        self.cellWidth = cellWidth
        cellHeight = cellWidth / CGFloat(max(0.2, pattern.cellAspect))
        margin = showNumbers ? 30 : 0
        self.showGridLines = showGridLines
    }

    var gridSize: CGSize {
        CGSize(width: CGFloat(columns) * cellWidth, height: CGFloat(rows) * cellHeight)
    }

    var totalSize: CGSize {
        CGSize(width: gridSize.width + margin * 2, height: gridSize.height + margin * 2)
    }

    var gridRect: CGRect {
        CGRect(origin: CGPoint(x: margin, y: margin), size: gridSize)
    }

    func rect(x: Int, y: Int) -> CGRect {
        CGRect(x: margin + CGFloat(x) * cellWidth, y: margin + CGFloat(y) * cellHeight, width: cellWidth, height: cellHeight)
    }

    /// The row or column whose number is shown at a point in the margin, if any.
    func header(at point: CGPoint) -> GridHeader? {
        guard margin > 0, columns > 0, rows > 0 else { return nil }
        let grid = gridRect
        let total = totalSize
        let inLeftOrRight = (point.x >= 0 && point.x < grid.minX) || (point.x >= grid.maxX && point.x < total.width)
        let inTopOrBottom = (point.y >= 0 && point.y < grid.minY) || (point.y >= grid.maxY && point.y < total.height)
        if inLeftOrRight, point.y >= grid.minY, point.y < grid.maxY {
            let y = Int(((point.y - margin) / cellHeight).rounded(.down))
            return GridHeader(axis: .row, index: min(max(y, 0), rows - 1))
        }
        if inTopOrBottom, point.x >= grid.minX, point.x < grid.maxX {
            let x = Int(((point.x - margin) / cellWidth).rounded(.down))
            return GridHeader(axis: .column, index: min(max(x, 0), columns - 1))
        }
        return nil
    }

    /// The row or column index at a point, measured along one axis and clamped to the grid.
    func index(along axis: GridHeader.Axis, at point: CGPoint) -> Int {
        switch axis {
        case .row:
            return min(max(Int(((point.y - margin) / cellHeight).rounded(.down)), 0), rows - 1)
        case .column:
            return min(max(Int(((point.x - margin) / cellWidth).rounded(.down)), 0), columns - 1)
        }
    }

    /// The cell under a point. With `clamped` points outside the grid snap to the nearest edge cell.
    func cell(at point: CGPoint, clamped: Bool = false) -> GridPoint? {
        guard columns > 0, rows > 0 else { return nil }
        var x = Int(((point.x - margin) / cellWidth).rounded(.down))
        var y = Int(((point.y - margin) / cellHeight).rounded(.down))
        if clamped {
            x = min(max(x, 0), columns - 1)
            y = min(max(y, 0), rows - 1)
            return GridPoint(x: x, y: y)
        }
        guard x >= 0, y >= 0, x < columns, y < rows else { return nil }
        return GridPoint(x: x, y: y)
    }
}

/// Draws a pattern into a SwiftUI `GraphicsContext`. Used both on screen and for export.
enum GridRenderer {
    static func draw(_ pattern: Pattern, layout: GridLayout, highlightRow: Int?, in context: inout GraphicsContext) {
        let gridRect = layout.gridRect
        let width = pattern.width
        let round = pattern.craft.roundCells

        // Background
        context.fill(Path(gridRect), with: .color(pattern.background.color))

        // Colored cells: one path per palette color keeps drawing fast for large charts.
        var paths = Array(repeating: Path(), count: pattern.palette.count)
        var holes = Path()
        for y in 0..<pattern.height {
            for x in 0..<width {
                let c = pattern.colors[y * width + x]
                guard c >= 0, c < paths.count else { continue }
                let r = layout.rect(x: x, y: y)
                if round {
                    paths[c].addEllipse(in: r.insetBy(dx: r.width * 0.06, dy: r.height * 0.06))
                    if layout.cellWidth >= 8 {
                        holes.addEllipse(in: r.insetBy(dx: r.width * 0.36, dy: r.height * 0.36))
                    }
                } else {
                    paths[c].addRect(r)
                }
            }
        }
        let style = FillStyle(eoFill: false, antialiased: round)
        for (i, path) in paths.enumerated() where !path.isEmpty {
            context.fill(path, with: .color(pattern.palette[i].color.color), style: style)
        }
        if round && !holes.isEmpty {
            context.fill(holes, with: .color(pattern.background.color.opacity(0.85)))
        }

        drawSymbols(pattern, layout: layout, in: &context)

        if layout.showGridLines && layout.cellWidth >= 4 {
            drawGridLines(pattern, layout: layout, in: &context)
        }
        context.stroke(Path(gridRect), with: .color(.black.opacity(0.8)), lineWidth: 1.5)

        if let row = highlightRow, row >= 0, row < pattern.height {
            let rowRect = CGRect(
                x: gridRect.minX,
                y: gridRect.minY + CGFloat(row) * layout.cellHeight,
                width: gridRect.width,
                height: layout.cellHeight
            )
            let dim = Color.black.opacity(0.35)
            context.fill(Path(CGRect(x: gridRect.minX, y: gridRect.minY, width: gridRect.width, height: rowRect.minY - gridRect.minY)), with: .color(dim))
            context.fill(Path(CGRect(x: gridRect.minX, y: rowRect.maxY, width: gridRect.width, height: gridRect.maxY - rowRect.maxY)), with: .color(dim))
            context.stroke(Path(rowRect.insetBy(dx: -1, dy: -1)), with: .color(.orange), lineWidth: 3)
        }

        if layout.margin > 0 {
            drawNumbers(pattern, layout: layout, in: &context)
        }
    }

    private static func drawSymbols(_ pattern: Pattern, layout: GridLayout, in context: inout GraphicsContext) {
        let fontSize = min(layout.cellWidth, layout.cellHeight) * 0.72
        guard fontSize >= 6 else { return }
        let width = pattern.width
        var cache: [String: GraphicsContext.ResolvedText] = [:]

        for y in 0..<pattern.height {
            for x in 0..<width {
                let i = y * width + x
                let c = pattern.colors[i]
                let hasColor = c >= 0 && c < pattern.palette.count
                var glyph: String?
                if pattern.stitches[i] >= 0, let symbol = StitchSymbol(rawValue: pattern.stitches[i]) {
                    glyph = symbol.glyph
                } else if pattern.showSymbols && hasColor {
                    glyph = pattern.palette[c].symbol
                }
                guard let text = glyph, !text.isEmpty else { continue }

                let cellColor = hasColor ? pattern.palette[c].color : pattern.background
                let useWhite = cellColor.isDark
                let key = text + (useWhite ? "|w" : "|b")
                let resolved: GraphicsContext.ResolvedText
                if let cached = cache[key] {
                    resolved = cached
                } else {
                    let newText = context.resolve(
                        Text(text)
                            .font(.system(size: fontSize, weight: .semibold))
                            .foregroundColor(useWhite ? .white : .black)
                    )
                    cache[key] = newText
                    resolved = newText
                }
                let r = layout.rect(x: x, y: y)
                context.draw(resolved, at: CGPoint(x: r.midX, y: r.midY), anchor: .center)
            }
        }
    }

    private static func drawGridLines(_ pattern: Pattern, layout: GridLayout, in context: inout GraphicsContext) {
        let gridRect = layout.gridRect
        let every = pattern.gridMajorEvery
        let fromEnd = pattern.countsFromBottomRight
        var minor = Path()
        var major = Path()

        for x in 0...pattern.width {
            let px = gridRect.minX + CGFloat(x) * layout.cellWidth
            let counted = fromEnd ? pattern.width - x : x
            let isMajor = every > 0 && counted % every == 0 && x != 0 && x != pattern.width
            var line = Path()
            line.move(to: CGPoint(x: px, y: gridRect.minY))
            line.addLine(to: CGPoint(x: px, y: gridRect.maxY))
            if isMajor { major.addPath(line) } else { minor.addPath(line) }
        }
        for y in 0...pattern.height {
            let py = gridRect.minY + CGFloat(y) * layout.cellHeight
            let counted = fromEnd ? pattern.height - y : y
            let isMajor = every > 0 && counted % every == 0 && y != 0 && y != pattern.height
            var line = Path()
            line.move(to: CGPoint(x: gridRect.minX, y: py))
            line.addLine(to: CGPoint(x: gridRect.maxX, y: py))
            if isMajor { major.addPath(line) } else { minor.addPath(line) }
        }
        context.stroke(minor, with: .color(.black.opacity(0.22)), lineWidth: 0.5)
        context.stroke(major, with: .color(.black.opacity(0.65)), lineWidth: 1.2)
    }

    private static func drawNumbers(_ pattern: Pattern, layout: GridLayout, in context: inout GraphicsContext) {
        let gridRect = layout.gridRect
        let font = Font.system(size: 9).monospacedDigit()
        let color = Color.gray

        let rowStep = layout.cellHeight >= 11 ? 1 : (layout.cellHeight >= 5 ? 5 : 10)
        for y in 0..<pattern.height {
            let number = pattern.rowNumber(forY: y)
            guard rowStep == 1 || number % rowStep == 0 else { continue }
            let text = context.resolve(Text("\(number)").font(font).foregroundColor(color))
            let midY = gridRect.minY + (CGFloat(y) + 0.5) * layout.cellHeight
            context.draw(text, at: CGPoint(x: gridRect.minX - 4, y: midY), anchor: .trailing)
            context.draw(text, at: CGPoint(x: gridRect.maxX + 4, y: midY), anchor: .leading)
        }

        let columnStep = layout.cellWidth >= 18 ? 1 : (layout.cellWidth >= 6 ? 5 : 10)
        for x in 0..<pattern.width {
            let number = pattern.columnNumber(forX: x)
            guard columnStep == 1 || number % columnStep == 0 else { continue }
            let text = context.resolve(Text("\(number)").font(font).foregroundColor(color))
            let midX = gridRect.minX + (CGFloat(x) + 0.5) * layout.cellWidth
            context.draw(text, at: CGPoint(x: midX, y: gridRect.minY - 3), anchor: .bottom)
            context.draw(text, at: CGPoint(x: midX, y: gridRect.maxY + 3), anchor: .top)
        }
    }
}

/// Non-interactive view that draws a pattern.
struct GridCanvasView: View {
    let pattern: Pattern
    let layout: GridLayout
    var highlightRow: Int? = nil

    var body: some View {
        Canvas { context, _ in
            GridRenderer.draw(pattern, layout: layout, highlightRow: highlightRow, in: &context)
        }
        .frame(width: layout.totalSize.width, height: layout.totalSize.height)
    }
}
