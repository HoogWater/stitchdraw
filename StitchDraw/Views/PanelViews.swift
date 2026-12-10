import SwiftUI

// MARK: - Building blocks

struct SwatchView: View {
    let entry: PaletteEntry
    let isSelected: Bool
    let showSymbol: Bool
    var size: CGFloat = 34

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.18)
            .fill(entry.color.color)
            .frame(width: size, height: size)
            .overlay {
                if showSymbol {
                    Text(entry.symbol)
                        .font(.system(size: size * 0.5, weight: .semibold))
                        .foregroundColor(entry.color.isDark ? .white : .black)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.18)
                    .stroke(Color.primary.opacity(0.25), lineWidth: 1)
            )
            .padding(3)
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.18 + 3)
                    .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2.5)
            )
            .contentShape(Rectangle())
    }
}

struct ToolButton: View {
    let systemImage: String
    let title: String
    /// Hover text; defaults to the title.
    let helpText: String
    let isSelected: Bool
    let action: () -> Void

    init(tool: Tool, isSelected: Bool, action: @escaping () -> Void) {
        self.systemImage = tool.systemImage
        self.title = tool.title
        self.helpText = tool.helpText
        self.isSelected = isSelected
        self.action = action
    }

    init(systemImage: String, title: String, helpText: String? = nil, isSelected: Bool, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.title = title
        self.helpText = helpText ?? title
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17))
                .frame(width: 40, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(isSelected ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.1))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverHelp(helpText)
        .accessibilityLabel(title)
    }
}

struct PanelSection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Tools

struct ToolGrid: View {
    @Bindable var editor: EditorState

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(Tool.available) { tool in
                ToolButton(tool: tool, isSelected: editor.tool == tool) {
                    editor.tool = tool
                }
            }
        }
    }
}

// MARK: - Selection

/// Buttons for the select tool: cut, copy, paste, flip, rotate, delete, place.
struct SelectionControls: View {
    @Binding var pattern: Pattern
    @Bindable var editor: EditorState
    var horizontal = false

    var body: some View {
        let actions = SelectionActions(pattern: $pattern, editor: editor)
        if horizontal {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    buttons(actions)
                    placeButtons(actions)
                }
                .padding(.horizontal)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 6)], alignment: .leading, spacing: 6) {
                    buttons(actions)
                }
                HStack {
                    placeButtons(actions)
                }
                Text(hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var hint: String {
        if editor.floating != nil {
            return "Sleep het stuk naar de juiste plek, spiegel of draai het, en kies Plaatsen. Lege hokjes worden niet overgenomen."
        }
        return "Sleep over het patroon om een deel te selecteren. Sleep daarna binnen de selectie om hem te verplaatsen, of kopieer en plak hem."
    }

    @ViewBuilder
    private func buttons(_ actions: SelectionActions) -> some View {
        let hasSelection = actions.hasSelection
        actionButton("scissors", "Knippen (⌘X): kopieert de selectie en maakt het gebied leeg", enabled: hasSelection, action: actions.cut)
        actionButton("doc.on.doc", "Kopiëren (⌘C): kopieert de selectie, ook om in een ander patroon te plakken", enabled: hasSelection, action: actions.copy)
        actionButton("doc.on.clipboard", "Plakken (⌘V): plakt als los stuk dat je kunt verslepen, spiegelen en daarna plaatsen", enabled: actions.canPaste, action: actions.paste)
        actionButton("arrow.left.and.right.righttriangle.left.righttriangle.right", "Horizontaal spiegelen (⇧⌘H): links en rechts omwisselen; kabels en minderingen wisselen mee", enabled: hasSelection, action: actions.flipHorizontally)
        actionButton("arrow.up.and.down.righttriangle.up.righttriangle.down", "Verticaal spiegelen (⇧⌘V): boven en onder omwisselen", enabled: hasSelection, action: actions.flipVertically)
        actionButton("rotate.right", "Rechtsom draaien (⇧⌘R): een kwartslag met de klok mee", enabled: hasSelection, action: actions.rotateClockwise)
        actionButton("trash", "Selectie wissen: maakt de geselecteerde hokjes leeg", enabled: hasSelection, action: actions.deleteSelection)
        actionButton("square.dashed.inset.filled", "Alles selecteren (⌘A)", enabled: true, action: actions.selectAll)
    }

    @ViewBuilder
    private func placeButtons(_ actions: SelectionActions) -> some View {
        if editor.floating != nil {
            Button("Plaatsen", action: actions.place)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            Button("Annuleren", action: actions.cancel)
                .keyboardShortcut(.cancelAction)
        } else if editor.selection != nil {
            Button("Selectie opheffen", action: actions.cancel)
                .keyboardShortcut(.cancelAction)
        }
    }

    private func actionButton(_ systemImage: String, _ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        ToolButton(systemImage: systemImage, title: title, isSelected: false, action: action)
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.35)
    }
}

// MARK: - Palette

private struct PaletteEditTarget: Identifiable {
    let index: Int
    var id: Int { index }
}

struct PaletteGrid: View {
    @Binding var pattern: Pattern
    @Bindable var editor: EditorState
    var horizontal = false
    @State private var editTarget: PaletteEditTarget?
    @State private var showYarnPicker = false

    var body: some View {
        Group {
            if horizontal {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        swatches
                        addButton
                        yarnButton
                    }
                    .padding(.horizontal)
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 4)], alignment: .leading, spacing: 4) {
                    swatches
                    addButton
                    yarnButton
                }
            }
        }
        .sheet(isPresented: $showYarnPicker) {
            YarnPickerView(pattern: $pattern) { index in
                editor.selectColor(index)
            }
        }
        .sheet(item: $editTarget) { target in
            if pattern.palette.indices.contains(target.index) {
                PaletteEntryEditor(
                    entry: pattern.palette[target.index],
                    usage: pattern.usageCounts()[target.index],
                    canDelete: pattern.palette.count > 1,
                    onSave: { updated in
                        if pattern.palette.indices.contains(target.index) {
                            pattern.palette[target.index] = updated
                        }
                    },
                    onDelete: {
                        deleteColor(at: target.index)
                    }
                )
            }
        }
    }

    private var swatches: some View {
        ForEach(Array(pattern.palette.enumerated()), id: \.element.id) { index, entry in
            SwatchView(
                entry: entry,
                isSelected: editor.colorIndex == index && editor.tool.usesColor,
                showSymbol: pattern.showSymbols
            )
            .onTapGesture {
                if editor.colorIndex == index && editor.tool.usesColor {
                    // Tapping the selected color again opens its editor.
                    editTarget = PaletteEditTarget(index: index)
                } else {
                    editor.selectColor(index)
                }
            }
            .contextMenu {
                Button {
                    editTarget = PaletteEditTarget(index: index)
                } label: {
                    Label("Bewerken…", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    deleteColor(at: index)
                } label: {
                    Label("Verwijderen", systemImage: "trash")
                }
                .disabled(pattern.palette.count <= 1)
            }
            .hoverHelp("\(entry.name): klik om met deze kleur te tekenen, klik nogmaals om hem te bewerken. Rechtsklik voor meer opties.")
        }
    }

    private var addButton: some View {
        Button(action: addColor) {
            Image(systemName: "plus")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 34, height: 34)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.secondary, style: StrokeStyle(lineWidth: 1, dash: [3]))
                )
                .padding(3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverHelp("Kleur toevoegen: voegt een nieuwe kleur toe en opent de kleurkiezer")
        .accessibilityLabel("Kleur toevoegen")
    }

    private var yarnButton: some View {
        Button {
            showYarnPicker = true
        } label: {
            Image(systemName: "basket")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 34, height: 34)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.secondary, style: StrokeStyle(lineWidth: 1, dash: [3]))
                )
                .padding(3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverHelp("Garenkleur toevoegen: kies een kleur uit Scheepjes Catona, met nummer en naam")
        .accessibilityLabel("Garenkleur toevoegen")
    }

    private func addColor() {
        let entry = PaletteEntry(
            name: "Kleur \(pattern.palette.count + 1)",
            color: Pattern.suggestedColor(forIndex: pattern.palette.count),
            symbol: pattern.nextFreeSymbol()
        )
        pattern.palette.append(entry)
        let newIndex = pattern.palette.count - 1
        editor.selectColor(newIndex)
        editTarget = PaletteEditTarget(index: newIndex)
    }

    private func deleteColor(at index: Int) {
        guard pattern.palette.count > 1 else { return }
        pattern.removePaletteEntry(at: index)
        if editor.colorIndex > index {
            editor.colorIndex -= 1
        }
        editor.clampColor(paletteCount: pattern.palette.count)
    }
}

// MARK: - Stitch symbols

struct StitchGrid: View {
    let symbols: [StitchSymbol]
    @Bindable var editor: EditorState
    var horizontal = false

    var body: some View {
        if horizontal {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) { buttons }
                    .padding(.horizontal)
            }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 6)], alignment: .leading, spacing: 6) {
                buttons
            }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        ForEach(symbols) { symbol in
            let selected = editor.tool == .stitch && editor.stitch == symbol
            Button {
                editor.stitch = symbol
                editor.tool = .stitch
            } label: {
                Text(symbol.glyph)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 40, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(selected ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.1))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .hoverHelp("\(symbol.title): kies dit steeksymbool en klik of sleep in het patroon om het te plaatsen")
            .accessibilityLabel(symbol.title)
        }
        ToolButton(
            systemImage: "xmark.square",
            title: "Symbool wissen",
            helpText: "Symbool wissen: klik of sleep om steeksymbolen weg te halen; de kleur blijft staan",
            isSelected: editor.tool == .stitch && editor.stitch == nil
        ) {
            editor.stitch = nil
            editor.tool = .stitch
        }
    }
}

// MARK: - Usage overview

struct UsageList: View {
    let pattern: Pattern

    var body: some View {
        let counts = pattern.usageCounts()
        let total = counts.reduce(0, +)
        VStack(alignment: .leading, spacing: 6) {
            Text("\(pattern.width) × \(pattern.height) · \(total) gekleurde steken")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(Array(pattern.palette.enumerated()), id: \.element.id) { index, entry in
                if counts[index] > 0 {
                    HStack(spacing: 8) {
                        SwatchView(entry: entry, isSelected: false, showSymbol: pattern.showSymbols, size: 18)
                        Text(entry.name).lineLimit(1)
                        Spacer()
                        Text("\(counts[index])")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
            }
        }
    }
}

// MARK: - Containers

/// Right-hand panel on Mac and iPad.
struct SidePanel: View {
    @Binding var pattern: Pattern
    @Bindable var editor: EditorState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PanelSection("Positie") {
                    PositionInfo(pattern: pattern, editor: editor)
                }
                PanelSection("Gereedschap") {
                    ToolGrid(editor: editor)
                    Toggle(isOn: $editor.mirror) {
                        Label("Spiegelen", systemImage: "arrow.left.and.right")
                    }
                    .hoverHelp("Spiegelen: alles wat je tekent verschijnt ook gespiegeld aan de andere kant van het midden, voor symmetrische patronen")
                }
                if editor.tool == .select {
                    PanelSection("Selectie") {
                        SelectionControls(pattern: $pattern, editor: editor)
                    }
                }
                PanelSection("Kleuren") {
                    PaletteGrid(pattern: $pattern, editor: editor)
                    Text("Tik nogmaals op een kleur om hem te bewerken.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if !pattern.craft.stitchSymbols.isEmpty {
                    PanelSection("Steeksymbolen") {
                        StitchGrid(symbols: pattern.craft.stitchSymbols, editor: editor)
                    }
                }
                PanelSection("Overzicht") {
                    UsageList(pattern: pattern)
                }
            }
            .padding()
        }
    }
}

/// Bottom controls on iPhone.
struct CompactControls: View {
    @Binding var pattern: Pattern
    @Bindable var editor: EditorState

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Tool.available) { tool in
                        ToolButton(tool: tool, isSelected: editor.tool == tool) {
                            editor.tool = tool
                        }
                    }
                    ToolButton(systemImage: "arrow.left.and.right", title: "Spiegelen", isSelected: editor.mirror) {
                        editor.mirror.toggle()
                    }
                }
                .padding(.horizontal)
            }
            if editor.tool == .select {
                SelectionControls(pattern: $pattern, editor: editor, horizontal: true)
            } else if editor.tool == .stitch && !pattern.craft.stitchSymbols.isEmpty {
                StitchGrid(symbols: pattern.craft.stitchSymbols, editor: editor, horizontal: true)
            } else {
                PaletteGrid(pattern: $pattern, editor: editor, horizontal: true)
            }
        }
        .padding(.vertical, 8)
        .background(.bar)
    }
}

/// Where the pointer is on the canvas: column, row and the colour there,
/// plus the size of the selection while selecting.
struct PositionInfo: View {
    let pattern: Pattern
    let editor: EditorState

    var body: some View {
        let selection = editor.floating?.rect ?? editor.selection
        VStack(alignment: .leading, spacing: 4) {
            if let cell = editor.hoverCell, cell.x < pattern.width, cell.y < pattern.height {
                let colorIndex = pattern.colors[cell.y * pattern.width + cell.x]
                let entry = colorIndex >= 0 && colorIndex < pattern.palette.count ? pattern.palette[colorIndex] : nil
                Text("Kolom \(pattern.columnNumber(forX: cell.x)) · Rij \(pattern.rowNumber(forY: cell.y))")
                    .monospacedDigit()
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill((entry?.color ?? pattern.background).color)
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.secondary.opacity(0.5), lineWidth: 0.5))
                        .frame(width: 12, height: 12)
                    Text(entry?.name ?? "Leeg")
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Kolom – · Rij –")
                    .foregroundStyle(.secondary)
                Text("Beweeg over het patroon")
                    .foregroundStyle(.secondary)
            }
            if let selection {
                Text("Selectie \(selection.width) × \(selection.height)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
