import SwiftUI

/// Craft, size and display settings of a pattern.
struct PatternSettingsView: View {
    @Binding var pattern: Pattern
    @Environment(\.dismiss) private var dismiss

    @State private var draft: Pattern
    @State private var width: Int
    @State private var height: Int
    @State private var background: Color
    @State private var addRowsAtTop = true
    @State private var addColumnsAtLeft = false

    init(pattern: Binding<Pattern>) {
        _pattern = pattern
        let current = pattern.wrappedValue
        _draft = State(initialValue: current)
        _width = State(initialValue: current.width)
        _height = State(initialValue: current.height)
        _background = State(initialValue: current.background.color)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Techniek") {
                    Picker("Soort patroon", selection: $draft.craft) {
                        ForEach(Craft.allCases) { craft in
                            Label(craft.displayName, systemImage: craft.systemImage).tag(craft)
                        }
                    }
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Verhouding steek (breedte : hoogte)")
                            Spacer()
                            Text(String(format: "%.2f", draft.cellAspect))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $draft.cellAspect, in: 0.5...2.0, step: 0.05)
                    }
                }

                Section {
                    numberRow("Breedte (steken)", value: $width)
                    numberRow("Hoogte (rijen)", value: $height)
                    Picker("Rijen toevoegen/verwijderen", selection: $addRowsAtTop) {
                        Text("Bovenaan").tag(true)
                        Text("Onderaan").tag(false)
                    }
                    Picker("Kolommen toevoegen/verwijderen", selection: $addColumnsAtLeft) {
                        Text("Links").tag(true)
                        Text("Rechts").tag(false)
                    }
                } header: {
                    Text("Afmetingen")
                } footer: {
                    Text("Maximaal \(Pattern.maxDimension) × \(Pattern.maxDimension). Bij verkleinen vallen steken aan de gekozen kant weg.")
                }

                Section("Weergave") {
                    Stepper(value: $draft.gridMajorEvery, in: 0...50) {
                        Text(draft.gridMajorEvery == 0 ? "Geen dikke rasterlijnen" : "Dikke lijn elke \(draft.gridMajorEvery) steken")
                    }
                    Toggle("Kleursymbolen in de vakjes tonen", isOn: $draft.showSymbols)
                    ColorPicker("Achtergrondkleur", selection: $background, supportsOpacity: false)
                }

                Section("Notities") {
                    TextEditor(text: $draft.notes)
                        .frame(minHeight: 100)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Patroon-instellingen")
            .onChange(of: draft.craft) { _, newCraft in
                draft.cellAspect = newCraft.defaultCellAspect
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleren") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Toepassen", action: apply)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 600)
        #endif
    }

    private func numberRow(_ title: String, value: Binding<Int>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title, value: value, format: .number)
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(width: 70)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
            Stepper(title, value: value, in: 1...Pattern.maxDimension)
                .labelsHidden()
        }
    }

    private func apply() {
        var result = draft
        result.background = RGBAColor(background)
        let newWidth = Pattern.clampDimension(width)
        let newHeight = Pattern.clampDimension(height)
        result.resize(width: newWidth, height: newHeight, addRowsAtTop: addRowsAtTop, addColumnsAtLeft: addColumnsAtLeft)
        if result != pattern {
            pattern = result
        }
        dismiss()
    }
}
