import SwiftUI
import UniformTypeIdentifiers
import ImageIO

/// Printable chart: title, grid with row numbers, and a color legend.
struct ExportChartView: View {
    let pattern: Pattern
    let title: String

    private var cellWidth: CGFloat {
        let longest = CGFloat(max(pattern.width, pattern.height))
        return min(24, max(8, 2400 / longest))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(size: 26, weight: .bold))
            Text("\(pattern.width) × \(pattern.height) steken · \(pattern.craft.displayName)")
                .font(.system(size: 13))
                .foregroundColor(.gray)
            GridCanvasView(pattern: pattern, layout: GridLayout(pattern: pattern, cellWidth: cellWidth))
            LegendView(pattern: pattern)
            if !pattern.notes.isEmpty {
                Text(pattern.notes)
                    .font(.system(size: 12))
                    .frame(maxWidth: 600, alignment: .leading)
            }
        }
        .padding(32)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }
}

/// Legend of used colors and stitch symbols. Uses plain stacks so it renders in `ImageRenderer`.
struct LegendView: View {
    let pattern: Pattern

    private var usedColors: [(entry: PaletteEntry, count: Int)] {
        let counts = pattern.usageCounts()
        var result: [(entry: PaletteEntry, count: Int)] = []
        for i in pattern.palette.indices where counts[i] > 0 {
            result.append((entry: pattern.palette[i], count: counts[i]))
        }
        return result
    }

    private var usedStitches: [StitchSymbol] {
        let used = Set(pattern.stitches.filter { $0 >= 0 })
        return StitchSymbol.allCases.filter { used.contains($0.rawValue) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let colors = usedColors
            if !colors.isEmpty {
                Text("Kleuren").font(.system(size: 14, weight: .semibold))
                ForEach(0..<colors.count, id: \.self) { i in
                    let item = colors[i]
                    HStack(spacing: 8) {
                        SwatchView(entry: item.entry, isSelected: false, showSymbol: pattern.showSymbols, size: 18)
                        Text(item.entry.name).font(.system(size: 12))
                        Text(item.entry.color.hexString).font(.system(size: 11).monospaced()).foregroundColor(.gray)
                        Text("\(item.count) steken").font(.system(size: 12)).foregroundColor(.gray)
                    }
                }
            }
            let stitches = usedStitches
            if !stitches.isEmpty {
                Text("Symbolen").font(.system(size: 14, weight: .semibold)).padding(.top, 6)
                ForEach(stitches) { symbol in
                    HStack(spacing: 8) {
                        Text(symbol.glyph)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 18, height: 18)
                            .overlay(Rectangle().stroke(Color.gray, lineWidth: 1))
                        Text(symbol.title).font(.system(size: 12))
                    }
                }
            }
        }
        .foregroundColor(.black)
    }
}

@MainActor
enum ChartExporter {
    static func pngData(pattern: Pattern, title: String) -> Data? {
        let renderer = ImageRenderer(content: ExportChartView(pattern: pattern, title: title))
        renderer.scale = max(pattern.width, pattern.height) > 200 ? 1 : 2
        guard let image = renderer.cgImage else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    static func pdfData(pattern: Pattern, title: String) -> Data? {
        let renderer = ImageRenderer(content: ExportChartView(pattern: pattern, title: title))
        let data = NSMutableData()
        renderer.render { size, renderInContext in
            var box = CGRect(origin: .zero, size: size)
            guard let consumer = CGDataConsumer(data: data as CFMutableData),
                  let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else { return }
            pdf.beginPDFPage(nil)
            renderInContext(pdf)
            pdf.endPDFPage()
            pdf.closePDF()
        }
        return data.length > 0 ? data as Data : nil
    }
}
