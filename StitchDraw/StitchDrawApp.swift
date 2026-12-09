import SwiftUI

@main
struct StitchDrawApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: PatternDocument()) { file in
            EditorView(
                document: file.$document,
                title: file.fileURL?.deletingPathExtension().lastPathComponent ?? "Patroon"
            )
        }
        #if os(macOS)
        .defaultSize(width: 1200, height: 820)
        #endif
    }
}
