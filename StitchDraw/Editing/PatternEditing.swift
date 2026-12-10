import Foundation

extension Pattern {
    /// Fills the 4-connected area of equal color starting at `start`.
    mutating func floodFill(from start: GridPoint, with newColor: Int) {
        guard contains(start) else { return }
        let target = colors[index(of: start)]
        guard target != newColor else { return }
        var stack = [start]
        while let p = stack.popLast() {
            guard contains(p) else { continue }
            let i = index(of: p)
            guard colors[i] == target else { continue }
            colors[i] = newColor
            stack.append(GridPoint(x: p.x + 1, y: p.y))
            stack.append(GridPoint(x: p.x - 1, y: p.y))
            stack.append(GridPoint(x: p.x, y: p.y + 1))
            stack.append(GridPoint(x: p.x, y: p.y - 1))
        }
    }

    /// Cells on a straight line between two points (Bresenham).
    static func line(from a: GridPoint, to b: GridPoint) -> [GridPoint] {
        var points: [GridPoint] = []
        var x = a.x
        var y = a.y
        let dx = abs(b.x - a.x)
        let dy = -abs(b.y - a.y)
        let sx = a.x < b.x ? 1 : -1
        let sy = a.y < b.y ? 1 : -1
        var err = dx + dy
        while true {
            points.append(GridPoint(x: x, y: y))
            if x == b.x && y == b.y { break }
            let e2 = 2 * err
            if e2 >= dy {
                err += dy
                x += sx
            }
            if e2 <= dx {
                err += dx
                y += sy
            }
        }
        return points
    }

    /// Cells of a rectangle spanned by two corners.
    static func rectangle(from a: GridPoint, to b: GridPoint, filled: Bool) -> [GridPoint] {
        let minX = min(a.x, b.x), maxX = max(a.x, b.x)
        let minY = min(a.y, b.y), maxY = max(a.y, b.y)
        var points: [GridPoint] = []
        for y in minY...maxY {
            for x in minX...maxX where filled || x == minX || x == maxX || y == minY || y == maxY {
                points.append(GridPoint(x: x, y: y))
            }
        }
        return points
    }
}

// MARK: - Inserting and removing rows/columns

extension Pattern {
    /// How many rows or columns can still be added before reaching `maxDimension`.
    var rowsAvailable: Int { Pattern.maxDimension - height }
    var columnsAvailable: Int { Pattern.maxDimension - width }

    /// Inserts empty rows so that the first new row gets index `y` (0 = top);
    /// the rows from `y` downwards move down.
    mutating func insertRows(at y: Int, count: Int) {
        let y = min(max(y, 0), height)
        let count = min(count, rowsAvailable)
        guard count > 0 else { return }
        let empty = Array(repeating: Pattern.emptyCell, count: count * width)
        colors.insert(contentsOf: empty, at: y * width)
        stitches.insert(contentsOf: empty, at: y * width)
        height += count
        if let row = progressRow, row >= y { progressRow = row + count }
    }

    /// Inserts empty columns so that the first new column gets index `x` (0 = left).
    mutating func insertColumns(at x: Int, count: Int) {
        let x = min(max(x, 0), width)
        let count = min(count, columnsAvailable)
        guard count > 0 else { return }
        let newWidth = width + count
        var newColors: [Int] = []
        var newStitches: [Int] = []
        newColors.reserveCapacity(newWidth * height)
        newStitches.reserveCapacity(newWidth * height)
        let empty = Array(repeating: Pattern.emptyCell, count: count)
        for row in 0..<height {
            let start = row * width
            newColors += colors[start..<(start + x)]
            newColors += empty
            newColors += colors[(start + x)..<(start + width)]
            newStitches += stitches[start..<(start + x)]
            newStitches += empty
            newStitches += stitches[(start + x)..<(start + width)]
        }
        width = newWidth
        colors = newColors
        stitches = newStitches
    }

    /// Removes `count` rows starting at `y`; at least one row always remains.
    mutating func removeRows(at y: Int, count: Int) {
        guard y >= 0, y < height else { return }
        let count = min(count, height - y, height - 1)
        guard count > 0 else { return }
        colors.removeSubrange((y * width)..<((y + count) * width))
        stitches.removeSubrange((y * width)..<((y + count) * width))
        height -= count
        if let row = progressRow {
            progressRow = row >= y + count ? row - count : min(row, height - 1)
        }
    }

    /// Removes `count` columns starting at `x`; at least one column always remains.
    mutating func removeColumns(at x: Int, count: Int) {
        guard x >= 0, x < width else { return }
        let count = min(count, width - x, width - 1)
        guard count > 0 else { return }
        let newWidth = width - count
        var newColors: [Int] = []
        var newStitches: [Int] = []
        newColors.reserveCapacity(newWidth * height)
        newStitches.reserveCapacity(newWidth * height)
        for row in 0..<height {
            let start = row * width
            newColors += colors[start..<(start + x)]
            newColors += colors[(start + x + count)..<(start + width)]
            newStitches += stitches[start..<(start + x)]
            newStitches += stitches[(start + x + count)..<(start + width)]
        }
        width = newWidth
        colors = newColors
        stitches = newStitches
    }
}
