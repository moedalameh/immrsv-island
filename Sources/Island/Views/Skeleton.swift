// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// Development aid: with ISLAND_LOADING set, everything stays in its loading state.
enum Loading { static let isHeld = ProcessInfo.processInfo.environment["ISLAND_LOADING"] != nil }

/// Stands in for something that is still loading, with a light passing over it. Core Animation drives it.
struct Skeleton: NSViewRepresentable {
    var radius: CGFloat = 4

    final class Bone: NSView {
        private let sheen = CAGradientLayer()
        var radius: CGFloat = 4 { didSet { layer?.cornerRadius = radius } }
        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.09).cgColor
            layer?.cornerCurve = .continuous; layer?.masksToBounds = true
            sheen.colors = [0, 0.2, 0].map { NSColor.white.withAlphaComponent($0).cgColor }
            sheen.startPoint = CGPoint(x: 0, y: 0.5); sheen.endPoint = CGPoint(x: 1, y: 0.5)
            layer?.addSublayer(sheen)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layout() {
            super.layout()
            CATransaction.begin(); CATransaction.setDisableActions(true)
            sheen.frame = CGRect(x: 0, y: 0, width: 90, height: bounds.height)
            CATransaction.commit()
            run()
        }
        // Animations go on in a hidden view, and the window server draws for them.
        override func viewDidHide() { super.viewDidHide(); run() }
        override func viewDidUnhide() { super.viewDidUnhide(); run() }
        private func run() {
            sheen.removeAnimation(forKey: "pass")
            guard !isHiddenOrHasHiddenAncestor else { return }
            guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, bounds.width > 0 else { sheen.isHidden = true; return }
            let a = CABasicAnimation(keyPath: "position.x")
            a.fromValue = -60; a.toValue = max(bounds.width, 120) + 60
            a.duration = 1.2; a.repeatCount = .infinity; a.isRemovedOnCompletion = false
            // The same clock everywhere, so all of them light up together.
            a.beginTime = floor(CACurrentMediaTime() / 1.2) * 1.2
            a.calm()
            sheen.add(a, forKey: "pass")
        }
    }
    func makeNSView(context: Context) -> Bone { let b = Bone(); b.radius = radius; b.setAccessibilityLabel("Loading"); return b }
    func updateNSView(_ v: Bone, context: Context) { if v.radius != radius { v.radius = radius } }
}

extension View {
    /// Shows a placeholder of the same size until `isLoading` ends.
    func loading(_ isLoading: Bool, radius: CGFloat = 4) -> some View {
        opacity(isLoading ? 0 : 1).overlay { if isLoading { Skeleton(radius: radius).transition(.opacity) } }
            .animation(.easeOut(duration: 0.25), value: isLoading)
    }
}

/// Placeholder rows for a list.
struct SkeletonRows: View {
    let count: Int
    var height: CGFloat = 38
    var body: some View {
        VStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { i in
                HStack(spacing: 10) {
                    Skeleton(radius: 7).frame(width: height * 0.6, height: height * 0.6)
                    VStack(alignment: .leading, spacing: 5) {
                        Skeleton().frame(width: [150, 110, 180][i % 3], height: 9)
                        if height > 40 { Skeleton().frame(width: [230, 260, 200][i % 3], height: 8) }
                    }
                    Spacer()
                    Skeleton().frame(width: 34, height: 9)
                }
                .padding(.horizontal, 10).frame(height: height).background(Color.tile, in: .rect(cornerRadius: 11, style: .continuous)).opacity(1 - Double(i) * 0.25)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top).accessibilityElement(children: .ignore).accessibilityLabel("Loading")
    }
}
