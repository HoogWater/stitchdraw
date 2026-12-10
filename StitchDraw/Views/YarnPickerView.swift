import SwiftUI

/// Adds yarn colors (e.g. Scheepjes Catona) to the pattern palette.
struct YarnPickerView: View {
    @Binding var pattern: Pattern
    /// Called with the palette index of a color that was added, so it can be selected.
    var onAdd: (Int) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastYarnLine") private var lineID = YarnLine.all.first?.id ?? ""
    @State private var search = ""
    @State private var hoverHelp = HoverHelpCenter()

    private var line: YarnLine? {
        YarnLine.line(withID: lineID) ?? YarnLine.all.first
    }

    private var shownColors: [YarnColor] {
        guard let line else { return [] }
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return line.colors }
        return line.colors.filter {
            $0.number.localizedCaseInsensitiveContains(query) || $0.name.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if YarnLine.all.count > 1 {
                    Picker("Garen", selection: $lineID) {
                        ForEach(YarnLine.all) { line in
                            Text(line.title).tag(line.id)
                        }
                    }
                    .padding([.horizontal, .top])
                }
                TextField("Zoek op nummer of naam", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .padding()
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 12) {
                        ForEach(shownColors) { color in
                            swatch(color)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom)
                }
                Text("Kleuren zijn geschat aan de hand van de foto's van de fabrikant en kunnen iets afwijken van het echte garen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding()
            }
            .navigationTitle(line?.title ?? "Garen")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") { dismiss() }
                }
            }
        }
        .hoverHelpOverlay(hoverHelp)
        #if os(macOS)
        .frame(minWidth: 560, minHeight: 620)
        #endif
    }

    private func swatch(_ color: YarnColor) -> some View {
        let index = paletteIndex(of: color)
        let added = index != nil
        return Button {
            if let index {
                onAdd(index)
            } else {
                add(color)
            }
        } label: {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(color.color.color)
                    .frame(height: 54)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(added ? Color.accentColor : Color.primary.opacity(0.2), lineWidth: added ? 3 : 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        if added {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.white, Color.accentColor)
                                .padding(4)
                        }
                    }
                Text(color.number).font(.caption.bold()).monospacedDigit()
                Text(color.name).font(.caption2).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverHelp(added
            ? "\(color.number) \(color.name) staat al in het palet. Klik om hem te kiezen."
            : "\(color.number) \(color.name): klik om aan het palet toe te voegen")
    }

    private func paletteIndex(of color: YarnColor) -> Int? {
        guard let line else { return nil }
        let name = line.paletteName(for: color)
        return pattern.palette.firstIndex { $0.name == name }
    }

    private func add(_ color: YarnColor) {
        guard let line else { return }
        pattern.palette.append(line.paletteEntry(for: color, symbol: pattern.nextFreeSymbol()))
        onAdd(pattern.palette.count - 1)
    }
}
