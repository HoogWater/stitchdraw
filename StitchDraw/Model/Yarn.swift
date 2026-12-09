import Foundation

/// One color of a yarn line, e.g. Scheepjes Catona 247 Bluebird.
struct YarnColor: Hashable, Identifiable {
    let number: String
    let name: String
    let hex: UInt32

    var id: String { number }
    var color: RGBAColor { RGBAColor(hex: hex) }
}

/// A yarn line with its colors. Colors are estimated from the maker's swatch photos.
struct YarnLine: Hashable, Identifiable {
    let id: String
    let brand: String
    let name: String
    let colors: [YarnColor]

    var title: String { "\(brand) \(name)" }

    /// All yarn lines that come with the app. Add new lines here.
    static let all: [YarnLine] = [.scheepjesCatona]

    static func line(withID id: String) -> YarnLine? {
        all.first { $0.id == id }
    }

    /// Palette name for a color, e.g. "Catona 247 Bluebird".
    func paletteName(for color: YarnColor) -> String {
        "\(name) \(color.number) \(color.name)"
    }

    func paletteEntry(for color: YarnColor, symbol: String) -> PaletteEntry {
        PaletteEntry(name: paletteName(for: color), color: color.color, symbol: symbol)
    }

    /// All colors as palette entries (used when converting images).
    var paletteEntries: [PaletteEntry] {
        colors.enumerated().map { i, color in
            paletteEntry(for: color, symbol: i < Pattern.symbolCandidates.count ? Pattern.symbolCandidates[i] : "?")
        }
    }
}
