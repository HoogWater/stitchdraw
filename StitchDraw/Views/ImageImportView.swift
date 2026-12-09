import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// Converts a photo or image file into a chart.
@MainActor
struct ImageImportView: View {
    let craft: Craft
    let cellAspect: Double
    let onImport: (Pattern) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var sourceImage: CGImage?
    @State private var imageVersion = 0
    @State private var columns = 60
    @State private var colorCount = 8
    @State private var preview: Pattern?
    @State private var isWorking = false
    @State private var errorMessage: String?

    private struct Parameters: Equatable {
        let columns: Int
        let colors: Int
        let imageVersion: Int
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Afbeelding") {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Kies uit Foto's", systemImage: "photo.on.rectangle")
                    }
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Kies een bestand…", systemImage: "folder")
                    }
                    if let errorMessage {
                        Text(errorMessage).foregroundStyle(.red)
                    }
                }

                Section {
                    Stepper("Breedte: \(columns) steken", value: $columns, in: 5...300, step: 5)
                    Stepper("Aantal kleuren: \(colorCount)", value: $colorCount, in: 2...40)
                    if let preview {
                        Text("Resultaat: \(preview.width) × \(preview.height) steken, \(preview.palette.count) kleuren")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Omzetten")
                } footer: {
                    Text("Het huidige patroon wordt vervangen. Dit kun je ongedaan maken.")
                }

                Section("Voorbeeld") {
                    if isWorking {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                    } else if let preview {
                        previewView(preview)
                    } else {
                        Text("Kies eerst een afbeelding.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Afbeelding importeren")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleren") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gebruiken") {
                        if let preview {
                            onImport(preview)
                            dismiss()
                        }
                    }
                    .disabled(preview == nil || isWorking)
                }
            }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.image]) { result in
                switch result {
                case .success(let url):
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer {
                        if accessing { url.stopAccessingSecurityScopedResource() }
                    }
                    if let data = try? Data(contentsOf: url) {
                        setImage(data)
                    } else {
                        errorMessage = "Het bestand kon niet worden gelezen."
                    }
                case .failure:
                    errorMessage = "Het bestand kon niet worden geopend."
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { await loadPhoto(item) }
            }
            .task(id: Parameters(columns: columns, colors: colorCount, imageVersion: imageVersion)) {
                await regenerate()
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 640)
        #endif
    }

    private func previewView(_ pattern: Pattern) -> some View {
        let available: CGFloat = 300
        let byWidth = available / CGFloat(pattern.width)
        let byHeight = available * 1.3 / (CGFloat(pattern.height) / CGFloat(max(0.2, pattern.cellAspect)))
        let cell = max(1, min(byWidth, byHeight))
        let layout = GridLayout(pattern: pattern, cellWidth: cell, showNumbers: false, showGridLines: cell >= 6)
        return HStack {
            Spacer()
            GridCanvasView(pattern: pattern, layout: layout)
            Spacer()
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        do {
            if let data = try await item.loadTransferable(type: Data.self) {
                setImage(data)
            } else {
                errorMessage = "De foto kon niet worden geladen."
            }
        } catch {
            errorMessage = "De foto kon niet worden geladen."
        }
    }

    private func setImage(_ data: Data) {
        if let image = ImageConverter.cgImage(from: data) {
            sourceImage = image
            imageVersion += 1
            errorMessage = nil
        } else {
            errorMessage = "Dit bestandsformaat wordt niet herkend."
        }
    }

    private func regenerate() async {
        guard let image = sourceImage else {
            preview = nil
            return
        }
        isWorking = true
        let columns = self.columns
        let colors = self.colorCount
        let craft = self.craft
        let aspect = self.cellAspect
        let result = await Task.detached(priority: .userInitiated) {
            ImageConverter.makePattern(from: image, columns: columns, colorCount: colors, craft: craft, cellAspect: aspect)
        }.value
        guard !Task.isCancelled else { return }
        preview = result
        isWorking = false
        if result == nil {
            errorMessage = "De afbeelding kon niet worden omgezet."
        }
    }
}
