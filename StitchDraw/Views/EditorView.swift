import SwiftUI
import UniformTypeIdentifiers

private enum EditorSheet: String, Identifiable {
    case settings
    case importImage
    var id: String { rawValue }
}

/// Main window for one pattern document.
@MainActor
struct EditorView: View {
    @Binding var document: PatternDocument
    let title: String

    @State private var editor = EditorState()
    @State private var hoverHelp = HoverHelpCenter()
    @State private var activeSheet: EditorSheet?
    @State private var exportFile: ExportFile?
    @State private var exportType: UTType = .png
    @State private var showExporter = false
    @State private var showClearConfirmation = false
    @State private var exportFailed = false
    /// An image dropped onto the window, handed to the import sheet.
    @State private var droppedImage: Data?

    @Environment(\.undoManager) private var undoManager
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    private var isCompact: Bool {
        #if os(iOS)
        return horizontalSizeClass == .compact
        #else
        return false
        #endif
    }

    var body: some View {
        Group {
            if isCompact {
                VStack(spacing: 0) {
                    PatternCanvasArea(pattern: $document.pattern, editor: editor)
                    Divider()
                    CompactControls(pattern: $document.pattern, editor: editor)
                }
            } else {
                HStack(spacing: 0) {
                    PatternCanvasArea(pattern: $document.pattern, editor: editor)
                    Divider()
                    SidePanel(pattern: $document.pattern, editor: editor)
                        .frame(width: 290)
                }
            }
        }
        .onDrop(of: [.image, .fileURL], isTargeted: nil, perform: handleDrop)
        .toolbar { toolbarContent }
        .hoverHelpOverlay(hoverHelp)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .settings:
                PatternSettingsView(pattern: $document.pattern)
            case .importImage:
                ImageImportView(
                    craft: document.pattern.craft,
                    cellAspect: document.pattern.cellAspect,
                    currentPalette: document.pattern.palette,
                    initialImageData: droppedImage
                ) { imported in
                    var newPattern = imported
                    newPattern.notes = document.pattern.notes
                    newPattern.gridMajorEvery = document.pattern.gridMajorEvery
                    document.pattern = newPattern
                    editor.colorIndex = 0
                    editor.tool = .pencil
                    editor.zoomToFit(newPattern)
                }
            }
        }
        .fileExporter(isPresented: $showExporter, document: exportFile, contentType: exportType, defaultFilename: title) { _ in
            exportFile = nil
        }
        .confirmationDialog("Alle steken wissen?", isPresented: $showClearConfirmation, titleVisibility: .visible) {
            Button("Alles wissen", role: .destructive) {
                document.pattern.clearAll()
            }
        } message: {
            Text("Je kunt dit daarna nog ongedaan maken.")
        }
        .alert("Exporteren is mislukt", isPresented: $exportFailed) {
            Button("OK", role: .cancel) {}
        }
        .onAppear {
            editor.clampColor(paletteCount: document.pattern.palette.count)
        }
        .onChange(of: document.pattern.palette.count) { _, count in
            editor.clampColor(paletteCount: count)
        }
        .onChange(of: editor.tool) { _, tool in
            // Leaving the select tool places a pasted piece and drops the selection.
            if tool != .select {
                selectionActions.place()
                editor.selection = nil
            }
        }
        .onChange(of: document.pattern.width) { _, _ in
            editor.selection = nil
            editor.floating = nil
        }
        .onChange(of: document.pattern.height) { _, _ in
            editor.selection = nil
            editor.floating = nil
        }
        .focusedSceneValue(\.selectionActions, selectionActions)
        .focusedSceneValue(\.importImageAction, ImportImageAction { openImageImport() })
        .onChange(of: activeSheet) { _, sheet in
            if sheet == nil { droppedImage = nil }
        }
    }

    private func openImageImport(with data: Data? = nil) {
        droppedImage = data
        activeSheet = .importImage
    }

    /// Accepts an image (or image file) dragged onto the window and opens the import sheet.
    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        let open: @Sendable (Data?) -> Void = { data in
            guard let data else { return }
            Task { @MainActor in openImageImport(with: data) }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                open(data)
            }
            return true
        }
        if provider.canLoadObject(ofClass: URL.self) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image) else { return }
                open(try? Data(contentsOf: url))
            }
            return true
        }
        return false
    }

    private var selectionActions: SelectionActions {
        SelectionActions(pattern: $document.pattern, editor: editor)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                undoManager?.undo()
            } label: {
                Label("Ongedaan maken", systemImage: "arrow.uturn.backward")
            }
            .hoverHelp("Ongedaan maken (⌘Z): zet de laatste wijziging terug", inToolbar: true)

            Button {
                undoManager?.redo()
            } label: {
                Label("Opnieuw", systemImage: "arrow.uturn.forward")
            }
            .hoverHelp("Opnieuw (⇧⌘Z): voert een ongedaan gemaakte wijziging opnieuw uit", inToolbar: true)

            if !isCompact {
                Button {
                    editor.zoom(by: 1 / 1.25)
                } label: {
                    Label("Uitzoomen", systemImage: "minus.magnifyingglass")
                }
                .keyboardShortcut("-", modifiers: .command)
                .hoverHelp("Uitzoomen (⌘−): kleinere hokjes, meer van het patroon in beeld", inToolbar: true)

                Button {
                    editor.zoom(by: 1.25)
                } label: {
                    Label("Inzoomen", systemImage: "plus.magnifyingglass")
                }
                .keyboardShortcut("+", modifiers: .command)
                .hoverHelp("Inzoomen (⌘+): grotere hokjes, handig voor details", inToolbar: true)

                Button {
                    editor.zoomToFit(document.pattern)
                } label: {
                    Label("Passend maken", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
                }
                .keyboardShortcut("0", modifiers: .command)
                .hoverHelp("Zoom zodat het hele patroon in het venster past (⌘0)", inToolbar: true)
            }

            Toggle(isOn: $editor.isTracking) {
                Label("Volgmodus", systemImage: "flag")
            }
            .hoverHelp("Volgmodus: werk rij voor rij. Toont per rij hoeveel steken van elke kleur, in leesrichting. Klik op een rij om daarheen te springen.", inToolbar: true)

            patternMenu
        }
    }

    private var patternMenu: some View {
        Menu {
            if isCompact {
                Button {
                    editor.zoom(by: 1.25)
                } label: {
                    Label("Inzoomen", systemImage: "plus.magnifyingglass")
                }
                Button {
                    editor.zoom(by: 1 / 1.25)
                } label: {
                    Label("Uitzoomen", systemImage: "minus.magnifyingglass")
                }
                Button {
                    editor.zoomToFit(document.pattern)
                } label: {
                    Label("Passend maken", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
                }
                Divider()
            }
            Button {
                activeSheet = .settings
            } label: {
                Label("Instellingen en afmetingen…", systemImage: "slider.horizontal.3")
            }
            Button {
                openImageImport()
            } label: {
                Label("Afbeelding importeren…", systemImage: "photo")
            }
            Divider()
            Button {
                export(as: .png)
            } label: {
                Label("Exporteren als afbeelding (PNG)…", systemImage: "square.and.arrow.up")
            }
            Button {
                export(as: .pdf)
            } label: {
                Label("Exporteren als PDF…", systemImage: "doc.richtext")
            }
            Divider()
            Button {
                document.pattern.flipHorizontally()
            } label: {
                Label("Horizontaal spiegelen", systemImage: "arrow.left.and.right")
            }
            Button {
                document.pattern.flipVertically()
            } label: {
                Label("Verticaal spiegelen", systemImage: "arrow.up.and.down")
            }
            Button {
                document.pattern.rotateClockwise()
            } label: {
                Label("Rechtsom draaien", systemImage: "rotate.right")
            }
            Button {
                document.pattern.removeUnusedColors()
                editor.clampColor(paletteCount: document.pattern.palette.count)
            } label: {
                Label("Ongebruikte kleuren verwijderen", systemImage: "paintpalette")
            }
            Divider()
            Button(role: .destructive) {
                showClearConfirmation = true
            } label: {
                Label("Alles wissen…", systemImage: "trash")
            }
        } label: {
            Label("Patroon", systemImage: "ellipsis.circle")
        }
        .hoverHelp("Patroon: instellingen en afmetingen, afbeelding importeren, exporteren, spiegelen, draaien en wissen", inToolbar: true)
    }

    private func export(as type: UTType) {
        let data: Data?
        if type == .pdf {
            data = ChartExporter.pdfData(pattern: document.pattern, title: title)
        } else {
            data = ChartExporter.pngData(pattern: document.pattern, title: title)
        }
        guard let data else {
            exportFailed = true
            return
        }
        exportType = type
        exportFile = ExportFile(data: data)
        showExporter = true
    }
}

/// Opens the image import sheet of the active window (File menu).
struct ImportImageAction {
    let perform: () -> Void
}

struct ImportImageActionKey: FocusedValueKey {
    typealias Value = ImportImageAction
}

extension FocusedValues {
    var importImageAction: ImportImageAction? {
        get { self[ImportImageActionKey.self] }
        set { self[ImportImageActionKey.self] = newValue }
    }
}
