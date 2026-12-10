import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// Converts a photo or image file into a chart.
@MainActor
struct ImageImportView: View {
    let craft: Craft
    let cellAspect: Double
    /// The current pattern's colors, for "use my colors".
    let currentPalette: [PaletteEntry]
    /// An image dropped onto the editor, loaded right away.
    var initialImageData: Data?
    let onImport: (Pattern) -> Void

    private enum ColorMode: String, CaseIterable, Identifiable {
        case automatic, yarn, mine
        var id: String { rawValue }
        var title: String {
            switch self {
            case .automatic: return "Automatisch"
            case .yarn: return "Garen"
            case .mine: return "Mijn kleuren"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var sourceImage: CGImage?
    /// `sourceImage` with the background removed, computed once per image.
    @State private var subjectImage: CGImage?
    @State private var imageVersion = 0
    @State private var options = ImageConverter.Options()
    @AppStorage("importColorMode") private var colorMode = ColorMode.automatic
    @AppStorage("lastYarnLine") private var yarnLineID = YarnLine.all.first?.id ?? ""
    @State private var removeBackground = false
    @State private var preview: Pattern?
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var backgroundMessage: String?
    @State private var hoverHelp = HoverHelpCenter()

    private struct Parameters: Equatable {
        let options: ImageConverter.Options
        let removeBackground: Bool
        let imageVersion: Int
    }

    private var effectiveOptions: ImageConverter.Options {
        var result = options
        result.fixedPalette = colorMode == .mine ? currentPalette : nil
        result.yarnPalette = colorMode == .yarn ? selectedYarnLine?.paletteEntries : nil
        return result
    }

    private var selectedYarnLine: YarnLine? {
        YarnLine.line(withID: yarnLineID) ?? YarnLine.all.first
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
                    Stepper("Breedte: \(options.columns) steken", value: $options.columns, in: 5...300, step: 5)
                        .hoverHelp("Hoeveel steken breed het patroon wordt. De hoogte volgt uit de verhouding van de afbeelding.")
                    Picker("Kleuren", selection: $colorMode) {
                        ForEach(ColorMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .hoverHelp("Automatisch: kiest zelf de best passende kleuren. Garen: kiest uit Scheepjes Catona. Mijn kleuren: gebruikt alleen het palet van dit patroon.")
                    if colorMode == .yarn && YarnLine.all.count > 1 {
                        Picker("Garen", selection: $yarnLineID) {
                            ForEach(YarnLine.all) { line in
                                Text(line.title).tag(line.id)
                            }
                        }
                    }
                    if colorMode != .mine {
                        Stepper("Aantal kleuren: \(options.colorCount)", value: $options.colorCount, in: 2...40)
                            .hoverHelp("Minder kleuren geeft een rustiger patroon dat makkelijker te maken is.")
                    }
                    if let preview {
                        Text("Resultaat: \(preview.width) × \(preview.height) steken, \(preview.usageCounts().filter { $0 > 0 }.count) kleuren")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Omzetten")
                } footer: {
                    if colorMode == .mine {
                        Text("Gebruikt alleen de \(currentPalette.count) kleuren uit het palet van dit patroon, bijvoorbeeld de garens die je hebt.")
                    } else if colorMode == .yarn, let line = selectedYarnLine {
                        Text("Kiest de best passende kleuren uit \(line.title) (\(line.colors.count) kleuren). De kleuren zijn geschat en kunnen iets afwijken van het echte garen.")
                    } else {
                        Text("Het huidige patroon wordt vervangen. Dit kun je ongedaan maken.")
                    }
                }

                Section {
                    Toggle("Achtergrond verwijderen", isOn: $removeBackground)
                        .hoverHelp("Zoekt het onderwerp van de foto, haalt de rest weg en snijdt het patroon bij tot het onderwerp. De achtergrond wordt lege hokjes.")
                    if let backgroundMessage {
                        Text(backgroundMessage).foregroundStyle(.orange)
                    }
                    Picker("Losse steken opruimen", selection: $options.cleanup) {
                        ForEach(ImageConverter.Options.Cleanup.allCases) { level in
                            Text(level.title).tag(level)
                        }
                    }
                    .hoverHelp("Vervangt losse steken die nergens bij aansluiten door de kleur eromheen. Sterk ruimt ook kleine stukjes van twee steken op.")
                    slider("Helderheid", value: $options.brightness, in: -0.5...0.5)
                        .hoverHelp("Maakt de afbeelding lichter of donkerder voordat hij wordt omgezet.")
                    slider("Contrast", value: $options.contrast, in: 0.5...2)
                        .hoverHelp("Meer contrast maakt het verschil tussen licht en donker groter, zodat vormen duidelijker worden.")
                    slider("Verzadiging", value: $options.saturation, in: 0...2)
                        .hoverHelp("Meer verzadiging geeft feller kleuren; naar links wordt het grijzer.")
                    Button("Aanpassingen herstellen") {
                        options.brightness = 0
                        options.contrast = 1
                        options.saturation = 1
                        options.cleanup = .off
                    }
                    .disabled(options.brightness == 0 && options.contrast == 1 && options.saturation == 1 && options.cleanup == .off)
                } header: {
                    Text("Bewerken")
                } footer: {
                    Text("Achtergrond verwijderen werkt het best bij foto's met een duidelijk onderwerp; het patroon wordt dan bijgesneden tot het onderwerp.")
                }

                Section("Voorbeeld") {
                    if isWorking && preview == nil {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                    } else if let preview {
                        previewView(preview)
                            .opacity(isWorking ? 0.5 : 1)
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
            .onAppear {
                if let initialImageData, sourceImage == nil {
                    setImage(initialImageData)
                }
            }
            .task(id: Parameters(options: effectiveOptions, removeBackground: removeBackground, imageVersion: imageVersion)) {
                await regenerate()
            }
        }
        .hoverHelpOverlay(hoverHelp)
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 720)
        #endif
    }

    private func slider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        LabeledContent(title) {
            Slider(value: value, in: range)
                .frame(minWidth: 160)
        }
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
            subjectImage = nil
            backgroundMessage = nil
            imageVersion += 1
            errorMessage = nil
        } else {
            errorMessage = "Dit bestandsformaat wordt niet herkend."
        }
    }

    private func regenerate() async {
        guard let source = sourceImage else {
            preview = nil
            return
        }
        isWorking = true
        // Wait briefly so dragging a slider doesn't start a conversion for every step.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }

        var image = source
        if removeBackground {
            if let subject = subjectImage {
                image = subject
            } else if backgroundMessage == nil {
                let result = await Task.detached(priority: .userInitiated) {
                    try? ImageConverter.removeBackground(from: source)
                }.value
                guard !Task.isCancelled else { return }
                if let result {
                    subjectImage = result
                    backgroundMessage = nil
                    image = result
                } else {
                    backgroundMessage = "Er is geen duidelijk onderwerp gevonden; de hele afbeelding wordt gebruikt."
                }
            }
        } else {
            backgroundMessage = nil
        }

        let options = effectiveOptions
        let craft = self.craft
        let aspect = self.cellAspect
        let result = await Task.detached(priority: .userInitiated) {
            ImageConverter.makePattern(from: image, options: options, craft: craft, cellAspect: aspect)
        }.value
        guard !Task.isCancelled else { return }
        preview = result
        isWorking = false
        if result == nil {
            errorMessage = "De afbeelding kon niet worden omgezet."
        } else {
            errorMessage = nil
        }
    }
}
