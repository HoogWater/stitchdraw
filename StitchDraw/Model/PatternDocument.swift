import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// `.stitchdraw` files. Declared in Config/Info.plist (UTExportedTypeDeclarations).
    static let stitchPattern = UTType(exportedAs: "nl.hoogwater.stitchdraw.pattern")
}

/// The document type used by `DocumentGroup`. Documents live as files, so they can be
/// stored in iCloud Drive (the app's own "StitchDraw" folder) and sync between Mac,
/// iPad and iPhone automatically.
struct PatternDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.stitchPattern] }
    static var writableContentTypes: [UTType] { [.stitchPattern] }

    var pattern: Pattern

    init(pattern: Pattern = Pattern()) {
        self.pattern = pattern
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        pattern = try JSONDecoder().decode(Pattern.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(pattern)
        return FileWrapper(regularFileWithContents: data)
    }
}

/// Wraps exported PNG/PDF data so it can be saved with `fileExporter`.
struct ExportFile: FileDocument {
    static var readableContentTypes: [UTType] { [.png, .pdf] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
