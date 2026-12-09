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
