import Foundation

/// A cell coordinate. `x` runs left → right, `y` runs top → bottom.
struct GridPoint: Hashable {
    var x: Int
    var y: Int
}

/// One color in the pattern palette (a yarn, floss or bead color).
struct PaletteEntry: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var color: RGBAColor
    /// Symbol shown in symbol view (cross stitch charts), e.g. "■".
    var symbol: String
}

/// A run of identical cells in one row – used for row-by-row instructions.
struct ColorRun: Hashable {
    var color: Int
    var count: Int
}

/// The complete chart. Stored as JSON inside a `.stitchdraw` document.
struct Pattern: Codable, Equatable {
    static let currentVersion = 1
    static let maxDimension = 500
    static let emptyCell = -1

    var version: Int = Pattern.currentVersion
    var craft: Craft
    var width: Int
    var height: Int
    /// Width / height ratio of a cell.
    var cellAspect: Double
    var palette: [PaletteEntry]
    /// Palette index per cell (row-major), or `emptyCell` for the background.
    var colors: [Int]
    /// `StitchSymbol` raw value per cell, or `emptyCell`.
    var stitches: [Int]
    var background: RGBAColor
    /// Draw a heavier grid line every N cells (0 = never).
    var gridMajorEvery: Int
    /// Show each palette color's symbol inside the cells.
    var showSymbols: Bool
    /// Row (y) that is currently being worked in tracking mode.
    var progressRow: Int?
    var notes: String

    init(craft: Craft = .crochet, width: Int = 40, height: Int = 40, palette: [PaletteEntry] = Pattern.defaultPalette) {
        let w = Pattern.clampDimension(width)
        let h = Pattern.clampDimension(height)
        self.craft = craft
        self.width = w
        self.height = h
        self.cellAspect = craft.defaultCellAspect
        self.palette = palette
        self.colors = Array(repeating: Pattern.emptyCell, count: w * h)
        self.stitches = Array(repeating: Pattern.emptyCell, count: w * h)
        self.background = .white
        self.gridMajorEvery = 10
        self.showSymbols = craft == .crossStitch
        self.progressRow = nil
        self.notes = ""
    }

    static func clampDimension(_ value: Int) -> Int {
        min(max(value, 1), maxDimension)
    }

    // MARK: Codable (lenient, so damaged or newer files still open)

    private enum CodingKeys: String, CodingKey {
        case version, craft, width, height, cellAspect, palette, colors, stitches
        case background, gridMajorEvery, showSymbols, progressRow, notes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        craft = try c.decodeIfPresent(Craft.self, forKey: .craft) ?? .generic
        width = Pattern.clampDimension(try c.decode(Int.self, forKey: .width))
        height = Pattern.clampDimension(try c.decode(Int.self, forKey: .height))
        cellAspect = try c.decodeIfPresent(Double.self, forKey: .cellAspect) ?? craft.defaultCellAspect
        palette = try c.decodeIfPresent([PaletteEntry].self, forKey: .palette) ?? []
        let count = width * height
        colors = Pattern.normalized(try c.decodeIfPresent([Int].self, forKey: .colors) ?? [], count: count, limit: palette.count)
        stitches = Pattern.normalized(try c.decodeIfPresent([Int].self, forKey: .stitches) ?? [], count: count, limit: nil)
        background = try c.decodeIfPresent(RGBAColor.self, forKey: .background) ?? .white
        gridMajorEvery = try c.decodeIfPresent(Int.self, forKey: .gridMajorEvery) ?? 10
        showSymbols = try c.decodeIfPresent(Bool.self, forKey: .showSymbols) ?? false
        progressRow = try c.decodeIfPresent(Int.self, forKey: .progressRow)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        if !(cellAspect.isFinite && cellAspect > 0.1 && cellAspect < 10) {
            cellAspect = craft.defaultCellAspect
        }
    }

    private static func normalized(_ values: [Int], count: Int, limit: Int?) -> [Int] {
        var result = Array(values.prefix(count))
        if result.count < count {
            result += Array(repeating: emptyCell, count: count - result.count)
        }
        if let limit {
            for i in result.indices where result[i] < emptyCell || result[i] >= limit {
                result[i] = emptyCell
            }
        }
        return result
    }

    // MARK: Cell access

    func contains(_ p: GridPoint) -> Bool {
        p.x >= 0 && p.y >= 0 && p.x < width && p.y < height
    }

    func index(of p: GridPoint) -> Int {
        p.y * width + p.x
    }

    func color(at p: GridPoint) -> Int {
        contains(p) ? colors[index(of: p)] : Pattern.emptyCell
    }

    func stitch(at p: GridPoint) -> Int {
        contains(p) ? stitches[index(of: p)] : Pattern.emptyCell
    }

    mutating func setColor(_ value: Int, at p: GridPoint) {
        guard contains(p) else { return }
        colors[index(of: p)] = value
    }

    mutating func setStitch(_ value: Int, at p: GridPoint) {
        guard contains(p) else { return }
        stitches[index(of: p)] = value
    }

    // MARK: Whole-pattern operations

    /// Changes the size. New rows are added (or removed) at the top or bottom,
    /// new columns at the left or right.
    mutating func resize(width newWidth: Int, height newHeight: Int, addRowsAtTop: Bool, addColumnsAtLeft: Bool) {
        let newW = Pattern.clampDimension(newWidth)
        let newH = Pattern.clampDimension(newHeight)
        guard newW != width || newH != height else { return }
        let dx = addColumnsAtLeft ? newW - width : 0
        let dy = addRowsAtTop ? newH - height : 0
        var newColors = Array(repeating: Pattern.emptyCell, count: newW * newH)
        var newStitches = Array(repeating: Pattern.emptyCell, count: newW * newH)
        for y in 0..<height {
            let ny = y + dy
            guard ny >= 0, ny < newH else { continue }
            for x in 0..<width {
                let nx = x + dx
                guard nx >= 0, nx < newW else { continue }
                newColors[ny * newW + nx] = colors[y * width + x]
                newStitches[ny * newW + nx] = stitches[y * width + x]
            }
        }
        width = newW
        height = newH
        colors = newColors
        stitches = newStitches
        if let row = progressRow {
            progressRow = min(max(row + dy, 0), newH - 1)
        }
    }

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
        if let row = progressRow { progressRow = height - 1 - row }
    }

    mutating func rotateClockwise() {
        var newColors = colors
        var newStitches = stitches
        // New width is the old height. Cell (x, y) moves to (height - 1 - y, x).
        for y in 0..<height {
            for x in 0..<width {
                let newIndex = x * height + (height - 1 - y)
                newColors[newIndex] = colors[y * width + x]
                newStitches[newIndex] = stitches[y * width + x]
            }
        }
        let oldWidth = width
        width = height
        height = oldWidth
        colors = newColors
        stitches = newStitches
        progressRow = nil
    }

    mutating func clearAll() {
        colors = Array(repeating: Pattern.emptyCell, count: width * height)
        stitches = Array(repeating: Pattern.emptyCell, count: width * height)
        progressRow = nil
    }

    // MARK: Palette

    /// Number of cells per palette index.
    func usageCounts() -> [Int] {
        var counts = Array(repeating: 0, count: palette.count)
        for c in colors where c >= 0 && c < counts.count {
            counts[c] += 1
        }
        return counts
    }

    /// Removes a palette entry. Cells using it become empty.
    mutating func removePaletteEntry(at index: Int) {
        guard palette.indices.contains(index) else { return }
        palette.remove(at: index)
        for i in colors.indices {
            if colors[i] == index {
                colors[i] = Pattern.emptyCell
            } else if colors[i] > index {
                colors[i] -= 1
            }
        }
    }

    mutating func removeUnusedColors() {
        let counts = usageCounts()
        var mapping = Array(repeating: Pattern.emptyCell, count: palette.count)
        var newPalette: [PaletteEntry] = []
        for (i, entry) in palette.enumerated() where counts[i] > 0 {
            mapping[i] = newPalette.count
            newPalette.append(entry)
        }
        guard !newPalette.isEmpty else { return }
        palette = newPalette
        for i in colors.indices where colors[i] >= 0 {
            colors[i] = mapping[colors[i]]
        }
    }

    func nextFreeSymbol() -> String {
        let used = Set(palette.map(\.symbol))
        return Pattern.symbolCandidates.first { !used.contains($0) } ?? "?"
    }

    static let symbolCandidates: [String] = [
        "■", "●", "▲", "◆", "★", "✚", "♥", "○", "□", "△", "◇", "☆", "×", "+", "=", "#",
        "%", "&", "@", "$", "/", "~", "^", "<", ">", "Ø", "Σ", "Ω", "λ", "π", "μ", "∆",
        "A", "B", "C", "D", "E", "F", "G", "H", "K", "L", "N", "P", "R", "S", "U", "Z",
        "1", "2", "3", "4", "5", "6", "7", "8", "9"
    ]

    static let defaultPalette: [PaletteEntry] = [
        PaletteEntry(name: "Wit", color: RGBAColor(hex: 0xFFFFFF), symbol: "○"),
        PaletteEntry(name: "Zwart", color: RGBAColor(hex: 0x1F1F1F), symbol: "■"),
        PaletteEntry(name: "Rood", color: RGBAColor(hex: 0xD62839), symbol: "●"),
        PaletteEntry(name: "Oranje", color: RGBAColor(hex: 0xF77F00), symbol: "▲"),
        PaletteEntry(name: "Geel", color: RGBAColor(hex: 0xFCBF49), symbol: "◆"),
        PaletteEntry(name: "Groen", color: RGBAColor(hex: 0x2A9D8F), symbol: "★"),
        PaletteEntry(name: "Blauw", color: RGBAColor(hex: 0x277DA1), symbol: "✚"),
        PaletteEntry(name: "Paars", color: RGBAColor(hex: 0x7B2CBF), symbol: "♥"),
        PaletteEntry(name: "Roze", color: RGBAColor(hex: 0xF28482), symbol: "□"),
        PaletteEntry(name: "Bruin", color: RGBAColor(hex: 0x7F5539), symbol: "△")
    ]

    private static let extraColors: [UInt32] = [
        0x8ECAE6, 0x219EBC, 0x023047, 0xFFB703, 0xFB8500, 0x606C38,
        0x283618, 0xDDA15E, 0xBC6C25, 0xE63946, 0xA8DADC, 0x457B9D
    ]

    static func suggestedColor(forIndex index: Int) -> RGBAColor {
        RGBAColor(hex: extraColors[index % extraColors.count])
    }

    // MARK: Row numbering & tracking

    var countsFromBottomRight: Bool { craft.numbersFromBottomRight }

    /// Human row number (1-based) for a y coordinate.
    func rowNumber(forY y: Int) -> Int {
        countsFromBottomRight ? height - y : y + 1
    }

    func y(forRowNumber number: Int) -> Int {
        countsFromBottomRight ? height - number : number - 1
    }

    /// Human column number (1-based) for an x coordinate.
    func columnNumber(forX x: Int) -> Int {
        countsFromBottomRight ? width - x : x + 1
    }

    /// The y coordinate of the row being worked in tracking mode.
    var trackingY: Int {
        let start = countsFromBottomRight ? height - 1 : 0
        return min(max(progressRow ?? start, 0), height - 1)
    }

    /// Moves the tracking row by a number of rows in working order (+1 = next row).
    mutating func moveTracking(by rows: Int) {
        let number = min(max(rowNumber(forY: trackingY) + rows, 1), height)
        progressRow = y(forRowNumber: number)
    }

    /// Color runs of a row in working order (right → left for knitting/crochet).
    func rowRuns(y: Int) -> [ColorRun] {
        guard y >= 0, y < height else { return [] }
        let xs: [Int] = countsFromBottomRight ? Array((0..<width).reversed()) : Array(0..<width)
        var runs: [ColorRun] = []
        for x in xs {
            let c = colors[y * width + x]
            if let last = runs.last, last.color == c {
                runs[runs.count - 1].count += 1
            } else {
                runs.append(ColorRun(color: c, count: 1))
            }
        }
        return runs
    }
}
