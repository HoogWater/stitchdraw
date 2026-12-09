import SwiftUI

@main
struct StitchDrawApp: App {
    init() {
        #if os(macOS)
        // With iCloud Drive enabled, macOS shows an Open panel at launch instead of a
        // new document. Start with a fresh, empty pattern instead (File › Open still works).
        UserDefaults.standard.register(defaults: ["NSShowAppCentricOpenPanelInsteadOfUntitledFile": false])
        #endif
    }

    var body: some Scene {
        DocumentGroup(newDocument: PatternDocument()) { file in
            EditorView(
                document: file.$document,
                title: file.fileURL?.deletingPathExtension().lastPathComponent ?? "Patroon"
            )
        }
        #if os(macOS)
        .defaultSize(width: 1200, height: 820)
        .commands {
            SelectionCommands()
        }
        #endif
    }
}
