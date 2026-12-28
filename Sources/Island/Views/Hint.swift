// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// Tooltips drawn by the island itself. The system's own never show for an app that is not in front, which Island never is.
@MainActor @Observable
final class HintModel {
    static let shared = HintModel()
    struct Hint: Equatable { var text: String; var anchor: CGRect }
    private(set) var hint: Hint?
    @ObservationIgnored private var owner: UUID?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var lastHidden = Date.distantPast

    func enter(_ id: UUID, _ text: String, _ anchor: @escaping () -> CGRect) {
        owner = id
        task?.cancel()
        // Only for a pointer that stays, so passing over a button shows nothing. A little sooner once one is up.
        let isMoving = hint != nil || lastHidden.timeIntervalSinceNow > -0.4
        if hint != nil { hint = nil; lastHidden = .now }
        task = Task {
            try? await Task.sleep(for: .milliseconds(isMoving ? 500 : 1100))
            guard !Task.isCancelled, owner == id else { return }
            hint = Hint(text: text, anchor: anchor())
            // Read by now. It comes back when the pointer does.
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled, owner == id { clear() }
        }
    }
    func change(_ id: UUID, _ text: String) { if owner == id, hint != nil { hint?.text = text } }
    func leave(_ id: UUID) { if owner == id { clear() } }
    func clear() {
        task?.cancel(); owner = nil
        if hint != nil { hint = nil; lastHidden = .now }
    }
}

extension EnvironmentValues {
    /// Where a page's top left corner sits inside the open island.
    // Not `@Entry`: that one needs all of Xcode, and Island also builds with only the Command Line Tools.
    var islandOrigin: CGPoint { get { self[IslandOrigin.self] } set { self[IslandOrigin.self] = newValue } }
}
private struct IslandOrigin: EnvironmentKey { static let defaultValue = CGPoint.zero }

extension View {
    /// Says what a control does while the pointer rests on it. Only for what you cannot tell by looking at it:
    /// an icon that could mean something else, or a fact that is not on screen. A control with a clear icon or a title has none.
    func hint(_ text: String) -> some View { modifier(HintModifier(text: text)) }
}

private struct HintModifier: ViewModifier {
    let text: String
    @State private var id = UUID()
    @State private var frame = CGRect.zero
    @Environment(\.islandOrigin) private var origin

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("page")) } action: { frame = $0 }
            .onHover { on in
                guard !text.isEmpty else { return }
                if on { HintModel.shared.enter(id, text) { frame.offsetBy(dx: origin.x, dy: origin.y) } } else { HintModel.shared.leave(id) }
            }
            .onChange(of: text) { _, new in HintModel.shared.change(id, new) }
            .onDisappear { HintModel.shared.leave(id) }
            .accessibilityHint(text)
    }
}

/// Covers the open island and draws the current tooltip above everything else.
struct HintLayer: View {
    let model: IslandModel
    @State private var size = CGSize.zero
    /// As wide as the text, up to where it wraps.
    private static func width(_ s: String) -> CGFloat {
        min(260, ceil((s as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium)]).width) + 2)
    }
    var body: some View {
        let height = model.size.height
        ZStack(alignment: .topLeading) {
            Color.clear
            if model.phase == .open, let h = HintModel.shared.hint {
                let below = h.anchor.maxY + 6 + size.height < height - 6
                Text(h.text).font(.system(size: 11, weight: .medium)).multilineTextAlignment(.leading)
                    .frame(width: Self.width(h.text), alignment: .leading).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(Color(white: 0.2), in: .rect(cornerRadius: 8, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.14)) }
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 2)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                    .offset(x: min(max(8, h.anchor.midX - size.width / 2), IslandModel.openWidth - size.width - 8),
                            y: below ? h.anchor.maxY + 6 : h.anchor.minY - 6 - size.height)
                    .opacity(size == .zero ? 0 : 1)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: HintModel.shared.hint)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
