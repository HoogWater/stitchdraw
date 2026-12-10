import SwiftUI
import Observation

/// Explanations that appear when the pointer rests on a button.
///
/// The system tooltips (`.help`) did not show up reliably on macOS 15, so the editor
/// draws its own label in an overlay over the whole window. `.help` is still set for
/// VoiceOver and as a fallback.
@Observable
final class HoverHelpCenter {
    /// Text shown right now, and the frame (global coordinates) of the control it belongs to.
    private(set) var text: String?
    private(set) var anchor: CGRect = .zero
    /// Toolbar buttons sit outside the window content, so their label is shown
    /// in the top-right corner of the content instead of next to the button.
    private(set) var inToolbar = false

    private var pending: Task<Void, Never>?
    private var owner: UUID?

    /// Delay before a label appears. Once one is visible, moving to the next button
    /// shows its label right away.
    private static let delay: Duration = .milliseconds(500)

    func hoverBegan(_ id: UUID, text: String, frame: CGRect, inToolbar: Bool) {
        pending?.cancel()
        owner = id
        if self.text != nil {
            show(text, frame: frame, inToolbar: inToolbar)
            return
        }
        pending = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.delay)
            guard !Task.isCancelled, let self, self.owner == id else { return }
            self.show(text, frame: frame, inToolbar: inToolbar)
        }
    }

    private func show(_ text: String, frame: CGRect, inToolbar: Bool) {
        self.text = text
        anchor = frame
        self.inToolbar = inToolbar
    }

    func hoverEnded(_ id: UUID) {
        guard owner == id else { return }
        pending?.cancel()
        owner = nil
        // Let a quick move to a neighbouring button keep the label open.
        pending = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, let self, self.owner == nil else { return }
            self.text = nil
        }
    }

    /// Hides the label immediately (for example when a button is clicked).
    func dismiss() {
        pending?.cancel()
        owner = nil
        text = nil
    }
}

private struct HoverHelpCenterKey: EnvironmentKey {
    static let defaultValue: HoverHelpCenter? = nil
}

extension EnvironmentValues {
    var hoverHelpCenter: HoverHelpCenter? {
        get { self[HoverHelpCenterKey.self] }
        set { self[HoverHelpCenterKey.self] = newValue }
    }
}

private struct HoverHelpModifier: ViewModifier {
    let text: String
    let inToolbar: Bool
    @Environment(\.hoverHelpCenter) private var center
    @State private var id = UUID()
    @State private var frame: CGRect = .zero

    func body(content: Content) -> some View {
        content
            .help(text)
            #if os(macOS)
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { frame = proxy.frame(in: .global) }
                        .onChange(of: proxy.frame(in: .global)) { _, newFrame in frame = newFrame }
                }
            }
            .onHover { hovering in
                guard let center else { return }
                if hovering {
                    center.hoverBegan(id, text: text, frame: frame, inToolbar: inToolbar)
                } else {
                    center.hoverEnded(id)
                }
            }
            .onDisappear { center?.hoverEnded(id) }
            #endif
    }
}

extension View {
    /// Shows `text` in a label when the pointer rests on this view (Mac), and sets it as
    /// the accessibility help / system tooltip everywhere.
    func hoverHelp(_ text: String, inToolbar: Bool = false) -> some View {
        modifier(HoverHelpModifier(text: text, inToolbar: inToolbar))
    }

    /// Draws hover-help labels for everything inside this view. Put it on the window's root view.
    func hoverHelpOverlay(_ center: HoverHelpCenter) -> some View {
        modifier(HoverHelpOverlay(center: center))
    }
}

private struct HoverHelpOverlay: ViewModifier {
    let center: HoverHelpCenter

    private static let maxWidth: CGFloat = 300

    func body(content: Content) -> some View {
        content
            .environment(\.hoverHelpCenter, center)
            #if os(macOS)
            .overlay(alignment: .topLeading) {
                GeometryReader { proxy in
                    if let text = center.text, center.inToolbar {
                        // Just below the toolbar, at the right where its buttons are.
                        label(text, alignment: .trailing)
                            .frame(width: proxy.size.width - 8, alignment: .trailing)
                            .offset(y: 6)
                            .transition(.opacity)
                    } else if let text = center.text {
                        let root = proxy.frame(in: .global)
                        let anchor = center.anchor.offsetBy(dx: -root.minX, dy: -root.minY)
                        // Below the control, unless it is near the bottom of the window.
                        let above = anchor.maxY > proxy.size.height - 90
                        let x = min(max(anchor.minX, 8), max(proxy.size.width - Self.maxWidth - 8, 8))
                        let y = above ? anchor.minY - 6 : max(anchor.maxY, 0) + 6
                        Group {
                            if above {
                                // Bottom of the label just above the control.
                                VStack(alignment: .leading, spacing: 0) {
                                    Spacer(minLength: 0)
                                    label(text)
                                }
                                .frame(height: max(y, 0))
                                .offset(x: x)
                            } else {
                                label(text)
                                    .offset(x: x, y: y)
                            }
                        }
                        .transition(.opacity)
                    }
                }
                .allowsHitTesting(false)
                .animation(.easeOut(duration: 0.12), value: center.text)
            }
            #endif
    }

    private func label(_ text: String, alignment: Alignment = .leading) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.primary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.15), lineWidth: 1))
            .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
            // Wraps long texts at maxWidth; short texts keep a snug box.
            .frame(maxWidth: Self.maxWidth, alignment: alignment)
    }
}
