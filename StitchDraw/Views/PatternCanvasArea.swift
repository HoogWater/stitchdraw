import SwiftUI

/// The scrollable, zoomable drawing surface.
struct PatternCanvasArea: View {
    @Binding var pattern: Pattern
    @Bindable var editor: EditorState

    @GestureState private var isDragging = false
    @State private var zoomStart: CGFloat?

    /// On iPhone/iPad one finger draws, so scrolling is only possible with the pan tool
    /// (or in tracking mode). On the Mac the trackpad/mouse wheel always scrolls.
    private var scrollLocked: Bool {
        #if os(macOS)
        return false
        #else
        return editor.tool != .pan && !editor.isTracking
        #endif
    }

    private var drawingEnabled: Bool {
        editor.tool != .pan && !editor.isTracking
    }

    var body: some View {
        let shown = editor.draft ?? pattern
        let layout = GridLayout(pattern: shown, cellWidth: editor.cellWidth)

        GeometryReader { geometry in
            ScrollView([.horizontal, .vertical]) {
                GridCanvasView(
                    pattern: shown,
                    layout: layout,
                    highlightRow: editor.isTracking ? shown.trackingY : nil
                )
                .contentShape(Rectangle())
                // Note: `.none` would also disable every gesture *inside* the view, including
                // the draw gesture attached just before; `.subviews` only disables this one.
                .gesture(drawGesture(layout: layout), including: drawingEnabled ? .all : .subviews)
                .gesture(trackingTap(layout: layout), including: editor.isTracking ? .all : .subviews)
                .padding(24)
                .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
            }
            .scrollDisabled(scrollLocked)
        }
        .simultaneousGesture(magnifyGesture)
        .background(Color.gray.opacity(0.12))
        .onChange(of: isDragging) { _, dragging in
            if !dragging, let result = editor.dragEnded() {
                pattern = result
            }
        }
        .overlay(alignment: .bottom) {
            if editor.isTracking {
                TrackingBar(pattern: $pattern) {
                    editor.isTracking = false
                }
                .padding()
            }
        }
    }

    private func drawGesture(layout: GridLayout) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($isDragging) { _, state, _ in
                state = true
            }
            .onChanged { value in
                guard let point = layout.cell(at: value.location, clamped: editor.isStroking) else { return }
                editor.dragChanged(to: point, pattern: pattern)
            }
    }

    private func trackingTap(layout: GridLayout) -> some Gesture {
        SpatialTapGesture()
            .onEnded { value in
                if let point = layout.cell(at: value.location) {
                    pattern.progressRow = point.y
                }
            }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if zoomStart == nil {
                    zoomStart = editor.cellWidth
                    editor.cancelStroke(waitForRelease: isDragging)
                }
                let base = zoomStart ?? editor.cellWidth
                editor.cellWidth = min(max(base * value.magnification, EditorState.minCellWidth), EditorState.maxCellWidth)
            }
            .onEnded { _ in
                zoomStart = nil
            }
    }
}
