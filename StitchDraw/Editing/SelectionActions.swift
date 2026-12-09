import SwiftUI

/// Copy, cut, paste and transform actions for the selection of one editor window.
/// Used by the side panel and by the Edit menu (through a focused scene value).
@MainActor
struct SelectionActions {
    let pattern: Binding<Pattern>
    let editor: EditorState

    private var clipboard: PatternClipboard { .shared }

    /// The selected cells, limited to the pattern.
    private var selectedRect: GridRect? {
        editor.selection?.clamped(width: pattern.wrappedValue.width, height: pattern.wrappedValue.height)
    }

    var hasSelection: Bool { editor.floating != nil || selectedRect != nil }
    var canPaste: Bool { clipboard.clip != nil }

    func selectAll() {
        place()
        let p = pattern.wrappedValue
        editor.tool = .select
        editor.selection = GridRect(x: 0, y: 0, width: p.width, height: p.height)
    }

    func copy() {
        if let floating = editor.floating {
            clipboard.clip = floating.clip
        } else if let rect = selectedRect {
            clipboard.clip = pattern.wrappedValue.clip(in: rect)
        }
    }

    func cut() {
        if let floating = editor.floating {
            clipboard.clip = floating.clip
            discard(floating)
        } else if let rect = selectedRect {
            clipboard.clip = pattern.wrappedValue.clip(in: rect)
            pattern.wrappedValue.clear(rect)
        }
    }

    /// Pastes the clipboard as a floating piece that can be moved, flipped and then placed.
    func paste() {
        guard let clip = clipboard.clip else { return }
        place()
        editor.floating = FloatingClip(clip: clip, origin: pasteOrigin(for: clip))
        editor.selection = nil
        editor.tool = .select
    }

    /// Right next to where it was copied from if it fits there, otherwise on top of it.
    private func pasteOrigin(for clip: PatternClip) -> GridPoint {
        let p = pattern.wrappedValue
        guard let source = clip.sourceOrigin else { return GridPoint(x: 0, y: 0) }
        if source.x + 2 * clip.width <= p.width {
            return GridPoint(x: source.x + clip.width, y: source.y)
        }
        if source.y + 2 * clip.height <= p.height {
            return GridPoint(x: source.x, y: source.y + clip.height)
        }
        return GridPoint(
            x: min(max(source.x, 0), max(p.width - clip.width, 0)),
            y: min(max(source.y, 0), max(p.height - clip.height, 0))
        )
    }

    func deleteSelection() {
        if let floating = editor.floating {
            discard(floating)
        } else if let rect = selectedRect {
            pattern.wrappedValue.clear(rect)
        }
    }

    func flipHorizontally() {
        transform { $0.flipHorizontally() }
    }

    func flipVertically() {
        transform { $0.flipVertically() }
    }

    func rotateClockwise() {
        transform { $0.rotateClockwise() }
    }

    /// Transforms the floating piece, or the selected cells in place (one undo step).
    private func transform(_ change: (inout PatternClip) -> Void) {
        if editor.floating != nil {
            change(&editor.floating!.clip)
            return
        }
        guard let rect = selectedRect, var clip = pattern.wrappedValue.clip(in: rect) else { return }
        change(&clip)
        var updated = pattern.wrappedValue
        updated.clear(rect)
        updated.stamp(clip, at: rect.origin)
        pattern.wrappedValue = updated
        editor.selection = GridRect(x: rect.x, y: rect.y, width: clip.width, height: clip.height)
            .clamped(width: updated.width, height: updated.height)
    }

    /// Fixes the floating piece into the pattern; it stays selected.
    func place() {
        guard let floating = editor.floating else { return }
        editor.floating = nil
        let updated = pattern.wrappedValue.placing(floating)
        pattern.wrappedValue = updated
        editor.selection = floating.rect.clamped(width: updated.width, height: updated.height)
    }

    /// Removes a floating piece for good: a lifted piece leaves its old area empty.
    private func discard(_ floating: FloatingClip) {
        editor.floating = nil
        if let source = floating.liftedFrom {
            pattern.wrappedValue.clear(source)
        }
    }

    /// Drops the floating piece (a lifted piece goes back where it was), or else clears the selection.
    func cancel() {
        if let floating = editor.floating {
            editor.floating = nil
            editor.selection = floating.liftedFrom
        } else {
            editor.selection = nil
        }
    }
}

// MARK: - Edit menu (macOS)

struct SelectionActionsKey: FocusedValueKey {
    typealias Value = SelectionActions
}

extension FocusedValues {
    var selectionActions: SelectionActions? {
        get { self[SelectionActionsKey.self] }
        set { self[SelectionActionsKey.self] = newValue }
    }
}

#if os(macOS)
import AppKit

/// Replaces Cut/Copy/Paste/Select All in the Edit menu. In a text field they keep
/// working on the text; otherwise they act on the pattern selection.
struct SelectionCommands: Commands {
    @FocusedValue(\.selectionActions) private var actions
    @FocusedValue(\.importImageAction) private var importImage

    var body: some Commands {
        CommandGroup(after: .importExport) {
            Button("Afbeelding importeren…") {
                importImage?.perform()
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])
            .disabled(importImage == nil)
        }
        CommandGroup(replacing: .pasteboard) {
            Button("Knippen") {
                perform(#selector(NSText.cut(_:))) { $0.cut() }
            }
            .keyboardShortcut("x")

            Button("Kopiëren") {
                perform(#selector(NSText.copy(_:))) { $0.copy() }
            }
            .keyboardShortcut("c")

            Button("Plakken") {
                perform(#selector(NSText.paste(_:))) { $0.paste() }
            }
            .keyboardShortcut("v")

            Button("Verwijderen") {
                perform(#selector(NSText.delete(_:))) { $0.deleteSelection() }
            }

            Button("Alles selecteren") {
                perform(#selector(NSText.selectAll(_:))) { $0.selectAll() }
            }
            .keyboardShortcut("a")

            Divider()

            Button("Selectie horizontaal spiegelen") {
                actions?.flipHorizontally()
            }
            .keyboardShortcut("h", modifiers: [.command, .shift])
            .disabled(actions == nil)

            Button("Selectie verticaal spiegelen") {
                actions?.flipVertically()
            }
            .keyboardShortcut("v", modifiers: [.command, .shift])
            .disabled(actions == nil)

            Button("Selectie rechtsom draaien") {
                actions?.rotateClockwise()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(actions == nil)
        }
    }

    private func perform(_ textAction: Selector, _ patternAction: (SelectionActions) -> Void) {
        if NSApp.keyWindow?.firstResponder is NSText {
            NSApp.sendAction(textAction, to: nil, from: nil)
        } else if let actions {
            patternAction(actions)
        }
    }
}
#endif
