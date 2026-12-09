import SwiftUI

/// Edits one palette color. Changes are applied when tapping "Klaar",
/// so all color-picker movements become a single undo step.
struct PaletteEntryEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entry: PaletteEntry
    @State private var color: Color
    let usage: Int
    let canDelete: Bool
    let onSave: (PaletteEntry) -> Void
    let onDelete: () -> Void

    init(entry: PaletteEntry, usage: Int, canDelete: Bool, onSave: @escaping (PaletteEntry) -> Void, onDelete: @escaping () -> Void) {
        _entry = State(initialValue: entry)
        _color = State(initialValue: entry.color.color)
        self.usage = usage
        self.canDelete = canDelete
        self.onSave = onSave
        self.onDelete = onDelete
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Naam", text: $entry.name)
                    ColorPicker("Kleur", selection: $color, supportsOpacity: false)
                    TextField("Symbool", text: $entry.symbol)
                    LabeledContent("Gebruikt", value: "\(usage) steken")
                } footer: {
                    Text("Het symbool wordt getoond in de symboolweergave (handig voor kruissteek).")
                }
                if canDelete {
                    Section {
                        Button("Kleur verwijderen", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Kleur bewerken")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleren") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Klaar") {
                        var updated = entry
                        updated.color = RGBAColor(color)
                        updated.symbol = String(updated.symbol.trimmingCharacters(in: .whitespaces).prefix(2))
                        if updated.name.trimmingCharacters(in: .whitespaces).isEmpty {
                            updated.name = "Kleur"
                        }
                        onSave(updated)
                        dismiss()
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 320)
        #endif
    }
}
