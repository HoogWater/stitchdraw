import Foundation

/// The kind of handicraft a chart is made for. Determines cell shape,
/// numbering direction and which stitch symbols are offered.
enum Craft: String, Codable, CaseIterable, Identifiable {
    case knitting
    case crochet
    case crossStitch
    case beads
    case generic

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .knitting: return "Breien"
        case .crochet: return "Haken"
        case .crossStitch: return "Kruissteek"
        case .beads: return "Strijkkralen / Kralen"
        case .generic: return "Pixel / overig"
        }
    }

    var systemImage: String {
        switch self {
        case .knitting: return "line.3.horizontal"
        case .crochet: return "link"
        case .crossStitch: return "xmark"
        case .beads: return "circle.grid.3x3"
        case .generic: return "square.grid.3x3"
        }
    }

    /// Width / height ratio of a single cell. Knitted stitches are wider than tall.
    var defaultCellAspect: Double {
        switch self {
        case .knitting: return 1.25
        default: return 1.0
        }
    }

    /// Knitting and crochet charts are read from the bottom right,
    /// so rows and columns are numbered from there.
    var numbersFromBottomRight: Bool {
        switch self {
        case .knitting, .crochet: return true
        default: return false
        }
    }

    /// Bead charts draw round cells.
    var roundCells: Bool { self == .beads }

    var stitchSymbols: [StitchSymbol] {
        StitchSymbol.symbols(for: self)
    }

    // Lenient decoding so files from newer versions still open.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Craft(rawValue: raw) ?? .generic
    }
}

/// Stitch symbols that can be placed in a cell on top of the color.
/// Raw values are stored in files, so never change existing numbers.
enum StitchSymbol: Int, Codable, CaseIterable, Identifiable {
    // Knitting
    case knit = 0
    case purl = 1
    case yarnOver = 2
    case knitTwoTogether = 3
    case slipSlipKnit = 4
    case slip = 5
    case noStitch = 6
    case cableRight = 7
    case cableLeft = 8
    case makeOne = 9
    case centralDoubleDecrease = 10
    case knitThroughBackLoop = 11
    case bobble = 12

    // Crochet
    case chain = 20
    case slipStitch = 21
    case singleCrochet = 22
    case halfDoubleCrochet = 23
    case doubleCrochet = 24
    case trebleCrochet = 25
    case magicRing = 26
    case increase = 27
    case decrease = 28
    case frontPost = 29

    var id: Int { rawValue }

    var glyph: String {
        switch self {
        case .knit: return "│"
        case .purl: return "•"
        case .yarnOver: return "○"
        case .knitTwoTogether: return "⁄"
        case .slipSlipKnit: return "\\"
        case .slip: return "V"
        case .noStitch: return "▪"
        case .cableRight: return "⟋"
        case .cableLeft: return "⟍"
        case .makeOne: return "M"
        case .centralDoubleDecrease: return "Λ"
        case .knitThroughBackLoop: return "Q"
        case .bobble: return "◉"
        case .chain: return "o"
        case .slipStitch: return "●"
        case .singleCrochet: return "×"
        case .halfDoubleCrochet: return "T"
        case .doubleCrochet: return "Ŧ"
        case .trebleCrochet: return "‡"
        case .magicRing: return "◎"
        case .increase: return "V"
        case .decrease: return "Λ"
        case .frontPost: return "Ⴈ"
        }
    }

    var title: String {
        switch self {
        case .knit: return "Rechte steek"
        case .purl: return "Averechte steek"
        case .yarnOver: return "Omslag"
        case .knitTwoTogether: return "2 samen breien (rechts hellend)"
        case .slipSlipKnit: return "Overhaling (links hellend)"
        case .slip: return "Steek afhalen"
        case .noStitch: return "Geen steek"
        case .cableRight: return "Kabel naar rechts"
        case .cableLeft: return "Kabel naar links"
        case .makeOne: return "Steek meerderen"
        case .centralDoubleDecrease: return "Dubbele minderingen (midden)"
        case .knitThroughBackLoop: return "Gedraaide rechte steek"
        case .bobble: return "Bobbel"
        case .chain: return "Losse"
        case .slipStitch: return "Halve vaste"
        case .singleCrochet: return "Vaste"
        case .halfDoubleCrochet: return "Half stokje"
        case .doubleCrochet: return "Stokje"
        case .trebleCrochet: return "Dubbel stokje"
        case .magicRing: return "Magische ring"
        case .increase: return "Meerderen"
        case .decrease: return "Minderen"
        case .frontPost: return "Reliëfstokje voor"
        }
    }

    /// The symbol to use when a chart is flipped horizontally: stitches that lean
    /// or cross to one side swap with their counterpart.
    var mirroredHorizontally: StitchSymbol {
        switch self {
        case .cableRight: return .cableLeft
        case .cableLeft: return .cableRight
        case .knitTwoTogether: return .slipSlipKnit
        case .slipSlipKnit: return .knitTwoTogether
        default: return self
        }
    }

    /// Mirrors a stored stitch value (`Pattern.emptyCell` and unknown values stay as they are).
    static func mirroredHorizontally(_ raw: Int) -> Int {
        StitchSymbol(rawValue: raw)?.mirroredHorizontally.rawValue ?? raw
    }

    static func symbols(for craft: Craft) -> [StitchSymbol] {
        switch craft {
        case .knitting:
            return [.knit, .purl, .yarnOver, .knitTwoTogether, .slipSlipKnit, .slip, .noStitch,
                    .cableRight, .cableLeft, .makeOne, .centralDoubleDecrease, .knitThroughBackLoop, .bobble]
        case .crochet:
            return [.chain, .slipStitch, .singleCrochet, .halfDoubleCrochet, .doubleCrochet,
                    .trebleCrochet, .magicRing, .increase, .decrease, .frontPost]
        case .crossStitch, .beads, .generic:
            return []
        }
    }
}
