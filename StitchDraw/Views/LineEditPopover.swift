import SwiftUI

/// Popover for clicked (or dragged-over) row or column numbers: insert empty
/// rows/columns before or after them, or remove them.
struct LineEditPopover: View {
    @Binding var pattern: Pattern
    let target: GridHeader
    let onDone: () -> Void

    @AppStorage("insertLineCount") private var count = 1

    private var isRow: Bool { target.axis == .row }

    private func number(_ index: Int) -> Int {
        isRow ? pattern.rowNumber(forY: index) : pattern.columnNumber(forX: index)
    }

    private var available: Int {
        isRow ? pattern.rowsAvailable : pattern.columnsAvailable
    }

    private var size: Int {
        isRow ? pattern.height : pattern.width
    }

    /// "Rij 12" or "Rijen 10–14", in the chart's own numbering.
    private var title: String {
        guard target.count > 1 else { return "\(isRow ? "Rij" : "Kolom") \(number(target.first))" }
        let a = number(target.first), b = number(target.last)
        return "\(isRow ? "Rijen" : "Kolommen") \(min(a, b))–\(max(a, b))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                if target.count > 1 {
                    Text("\(target.count) \(isRow ? "rijen" : "kolommen") geselecteerd")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(isRow ? "Lege rijen invoegen" : "Lege kolommen invoegen")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Stepper(value: $count, in: 1...max(1, available)) {
                    Text("Aantal: \(count)")
                        .monospacedDigit()
                }
                HStack {
                    Button {
                        insert(before: true)
                    } label: {
                        Label(isRow ? "Boven" : "Links", systemImage: isRow ? "arrow.up.to.line" : "arrow.left.to.line")
                    }
                    Button {
                        insert(before: false)
                    } label: {
                        Label(isRow ? "Onder" : "Rechts", systemImage: isRow ? "arrow.down.to.line" : "arrow.right.to.line")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(available == 0)
                if available == 0 {
                    Text("Het patroon is al \(Pattern.maxDimension) \(isRow ? "rijen hoog" : "kolommen breed").")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            Button(role: .destructive) {
                remove()
            } label: {
                Label(target.count > 1 ? "\(target.count) \(isRow ? "rijen" : "kolommen") verwijderen" : "\(title) verwijderen", systemImage: "trash")
            }
            .disabled(target.count >= size)

            if target.count >= size {
                Text("Er moet minstens één \(isRow ? "rij" : "kolom") overblijven.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text(tip)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding()
        .frame(width: 290)
        .onAppear {
            count = min(max(count, 1), max(1, available))
        }
    }

    private var tip: String {
        #if os(macOS)
        return "Tip: sleep over de nummers of Shift-klik om meerdere \(isRow ? "rijen" : "kolommen") te selecteren."
        #else
        return "Tip: sleep over de nummers om meerdere \(isRow ? "rijen" : "kolommen") te selecteren."
        #endif
    }

    private func insert(before: Bool) {
        let at = before ? target.first : target.last + 1
        if isRow {
            pattern.insertRows(at: at, count: count)
        } else {
            pattern.insertColumns(at: at, count: count)
        }
        onDone()
    }

    private func remove() {
        if isRow {
            pattern.removeRows(at: target.first, count: target.count)
        } else {
            pattern.removeColumns(at: target.first, count: target.count)
        }
        onDone()
    }
}
