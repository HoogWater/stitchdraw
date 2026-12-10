import SwiftUI

/// The scrollable, zoomable drawing surface.
struct PatternCanvasArea: View {
    @Binding var pattern: Pattern
    @Bindable var editor: EditorState

    @GestureState private var isDragging = false
    @State private var zoomStart: CGFloat?
    /// Rows or columns picked by clicking/dragging over their numbers.
    @State private var header: GridHeader?
    /// Where a Shift-click extends the row/column selection from.
    @State private var headerAnchorIndex: Int?
    @State private var headerAnchorAxis: GridHeader.Axis?
    @State private var headerDragActive = false
    @State private var showHeaderPopover = false
    @State private var popoverAnchor: CGRect = .zero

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
        let base = editor.draft ?? pattern
        let shown = editor.floating.map { base.placing($0) } ?? base
        let layout = GridLayout(pattern: shown, cellWidth: editor.cellWidth)

        GeometryReader { geometry in
            ScrollView([.horizontal, .vertical]) {
                GridCanvasView(
                    pattern: shown,
                    layout: layout,
                    highlightRow: editor.isTracking ? shown.trackingY : nil
                )
                .overlay {
                    if let header, header.fits(shown) {
                        SelectionOutline(layout: layout, rect: header.rect(in: shown), isFloating: true)
                            .allowsHitTesting(false)
                    } else if let rect = editor.floating?.rect ?? editor.selection {
                        SelectionOutline(layout: layout, rect: rect, isFloating: editor.floating != nil)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                // Note: `.none` would also disable every gesture *inside* the view, including
                // the draw gesture attached just before; `.subviews` only disables this one.
                .gesture(drawGesture(layout: layout), including: drawingEnabled ? .all : .subviews)
                .gesture(trackingTap(layout: layout), including: editor.isTracking ? .all : .subviews)
                .simultaneousGesture(headerDrag(layout: layout))
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case .active(let location):
                        // Only write on a real change: every write redraws the side panel.
                        let cell = layout.cell(at: location)
                        if cell != editor.hoverCell { editor.hoverCell = cell }
                    case .ended:
                        editor.hoverCell = nil
                    }
                }
                .popover(isPresented: $showHeaderPopover, attachmentAnchor: .rect(.rect(popoverAnchor))) {
                    if let header {
                        LineEditPopover(pattern: $pattern, target: header) {
                            showHeaderPopover = false
                        }
                        .presentationCompactAdaptation(.popover)
                    }
                }
                .padding(24)
                .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
            }
            .scrollDisabled(scrollLocked)
            .onChange(of: geometry.size, initial: true) { _, size in
                editor.viewportSize = size
                // Fit the pattern to the window once, as soon as the real size is known.
                if !editor.didInitialFit, size.width > EditorState.canvasChrome, size.height > EditorState.canvasChrome {
                    editor.didInitialFit = true
                    editor.zoomToFit(pattern)
                }
            }
        }
        .simultaneousGesture(magnifyGesture)
        .background(Color.gray.opacity(0.12))
        .onChange(of: showHeaderPopover) { _, shown in
            if !shown && !headerDragActive { header = nil }
        }
        .onChange(of: pattern.width) { _, _ in headerAnchorIndex = nil }
        .onChange(of: pattern.height) { _, _ in headerAnchorIndex = nil }
        .onChange(of: isDragging) { _, dragging in
            if !dragging, let result = editor.dragEnded() {
                pattern = result
            }
            #if !os(macOS)
            // Without a pointer the position only follows the finger while drawing.
            if !dragging { editor.hoverCell = nil }
            #endif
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
                // Drags that start on the row/column numbers select rows/columns instead.
                guard editor.isStroking || layout.header(at: value.startLocation) == nil,
                      let point = layout.cell(at: value.location, clamped: editor.isStroking) else { return }
                if editor.hoverCell != point { editor.hoverCell = point }
                if let placed = editor.dragChanged(to: point, pattern: pattern) {
                    pattern = placed
                }
            }
    }

    /// Click a row/column number, drag along the numbers, or Shift-click (Mac) to pick
    /// several; releasing opens the insert/remove popover.
    private func headerDrag(layout: GridLayout) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                guard let start = layout.header(at: value.startLocation) else { return }
                if !headerDragActive {
                    // New click: Shift keeps the earlier anchor (same axis) to extend the range.
                    headerDragActive = true
                    if !(isShiftDown && headerAnchorAxis == start.axis && headerAnchorIndex != nil) {
                        headerAnchorIndex = start.first
                        headerAnchorAxis = start.axis
                    }
                    showHeaderPopover = false
                }
                let current = layout.index(along: start.axis, at: value.location)
                header = GridHeader(axis: start.axis, from: headerAnchorIndex ?? start.first, to: current)
            }
            .onEnded { value in
                headerDragActive = false
                guard layout.header(at: value.startLocation) != nil, header != nil else { return }
                popoverAnchor = CGRect(x: value.location.x - 4, y: value.location.y - 4, width: 8, height: 8)
                showHeaderPopover = true
            }
    }

    private var isShiftDown: Bool {
        #if os(macOS)
        return NSEvent.modifierFlags.contains(.shift)
        #else
        return false
        #endif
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

/// Dashed outline around the selection or the floating (pasted) piece.
private struct SelectionOutline: View {
    let layout: GridLayout
    let rect: GridRect
    let isFloating: Bool

    var body: some View {
        Canvas { context, _ in
            let topLeft = layout.rect(x: rect.x, y: rect.y)
            let frame = CGRect(
                x: topLeft.minX,
                y: topLeft.minY,
                width: CGFloat(rect.width) * layout.cellWidth,
                height: CGFloat(rect.height) * layout.cellHeight
            ).intersection(layout.gridRect.insetBy(dx: -1, dy: -1))
            guard !frame.isNull else { return }
            let path = Path(frame)
            if isFloating {
                context.fill(path, with: .color(Color.accentColor.opacity(0.08)))
            }
            context.stroke(path, with: .color(.white), lineWidth: 3)
            context.stroke(
                path,
                with: .color(isFloating ? Color.accentColor : .black),
                style: StrokeStyle(lineWidth: 2, dash: [5, 4])
            )
        }
        .frame(width: layout.totalSize.width, height: layout.totalSize.height)
    }
}
