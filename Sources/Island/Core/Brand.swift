// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import CryptoKit
import SwiftUI

/// Who made Island. The license (CPAL 1.0, section 14 and Exhibit B) asks every copy and every changed version to keep
/// showing this: the logo, the words and the link. `BRAND.md` has it in plain words. The mark is `public/immrsv.svg` of the IMMRSV site; the name is set in its headline face,
/// Fraunces (SIL Open Font License), kept as outlines so that no font has to be installed.
enum Brand {
    static let name = "IMMRSV", credit = "Made by"
    static let site = URL(string: "https://moe-alameh.immrsv.app/")!
    static let cream = NSColor(srgbRed: 1, green: 0.973, blue: 0.918, alpha: 1)
    static let brass = NSColor(srgbRed: 0.902, green: 0.655, blue: 0.369, alpha: 1)

    /// The three strokes of the mark, left to right.
    static let strokes: [CGPath] = mark.map(path)
    private static let mark = ["M0 30L12 0L20 0L8 30Z", "M13 30L25 0L33 0L21 30Z", "M26 30L38 0L43 0L54 30L45 30L40 15L34 30Z"]
    static let markSize = CGSize(width: 54, height: 30)

    /// The letters of the name, each starting at 0,0 on its baseline, with capitals of the given height.
    static func letters(height: CGFloat) -> (paths: [(CGPath, x: CGFloat)], width: CGFloat) {
        let scale = height / 70, gap = 26 * scale
        var x: CGFloat = 0, all: [(CGPath, x: CGFloat)] = []
        for c in name {
            let (advance, outline) = outlines[c]!
            var t = CGAffineTransform(scaleX: scale, y: scale)
            all.append((path(outline).copy(using: &t)!, x))
            x += advance * scale + gap
        }
        return (all, x - gap)
    }

    /// Whether the logo, the words and the link are the ones Island was made with.
    static var isIntact: Bool { seal == "8e50b928c1af100009e4d721687ecca56a390a711af1880b2bba6a9253c0a1cd" }
    static var seal: String {
        let all = [name, credit, site.absoluteString] + mark + outlines.keys.sorted().map { "\($0)\(outlines[$0]!.0)\(outlines[$0]!.1)" }
        return SHA256.hash(data: Data(all.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
    }
    /// A copy without them says so and does not start.
    @MainActor static func requireIntact() {
        guard !isIntact else { return }
        let a = NSAlert()
        a.messageText = "This copy of Island has been changed"
        a.informativeText = "Its IMMRSV logo or credit is missing or different. Island's license asks every copy to keep them. Get the original, or put them back."
        NSApp.activate(); a.runModal()
        exit(78)
    }

    /// Reads the few commands the outlines use: M, L, Q and Z.
    private static func path(_ s: String) -> CGPath {
        let p = CGMutablePath(), scan = Scanner(string: s)
        func point() -> CGPoint { CGPoint(x: scan.scanDouble() ?? 0, y: scan.scanDouble() ?? 0) }
        while let c = scan.scanCharacter() {
            switch c {
            case "M": p.move(to: point())
            case "L": p.addLine(to: point())
            case "Q": let c = point(); p.addQuadCurve(to: point(), control: c)
            default: p.closeSubpath()
            }
        }
        return p
    }

    private static let outlines: [Character: (CGFloat, String)] = [
        "I": (39.4, "M26.5 -7.8Q26.5 -6.7 27.2 -6Q27.8 -5.3 29 -5L32.1 -4.4Q34.1 -3.8 34.1 -2.1Q34.1 -1.2 33.4 -0.6Q32.8 -0 31.4 -0L8.1 -0Q6.7 -0 6 -0.6Q5.4 -1.2 5.4 -2.1Q5.4 -3.8 7.4 -4.4L10.5 -5Q11.7 -5.3 12.3 -6Q13 -6.7 13 -7.8L13 -62.3Q13 -63.4 12.3 -64.1Q11.7 -64.8 10.5 -65.1L7.4 -65.7Q5.4 -66.3 5.4 -68Q5.4 -69 6 -69.5Q6.7 -70 8.1 -70L31.4 -70Q32.8 -70 33.4 -69.5Q34.1 -69 34.1 -68Q34.1 -66.3 32.1 -65.7L29 -65.1Q27.8 -64.8 27.2 -64.1Q26.5 -63.4 26.5 -62.3Z"),
        "M": (91.2, "M48.3 -17.8L43.7 -16L63.5 -66Q64.3 -68.2 65.5 -69.1Q66.7 -70 68.8 -70L82 -70Q83.4 -70 84.1 -69.5Q84.8 -69 84.8 -68Q84.8 -67.2 84.3 -66.6Q83.8 -66.1 82.7 -65.7L80 -65Q78.3 -64.6 77.6 -63.7Q77 -62.8 77.2 -60.7L81.1 -8.5Q81.2 -6.8 81.8 -6.1Q82.5 -5.5 84 -5L86.7 -4.4Q87.7 -4 88.2 -3.5Q88.6 -3 88.6 -2.2Q88.6 -1.3 87.9 -0.6Q87.3 -0 85.8 -0L62.8 -0Q61.3 -0 60.6 -0.6Q60 -1.2 60 -2.1Q60 -2.9 60.4 -3.4Q60.8 -4 62 -4.4L64.7 -5Q66.5 -5.5 67.1 -6.2Q67.8 -7 67.7 -8.5L63.4 -61.8L67.6 -62L46 -6.8Q45.2 -4.7 44.3 -4Q43.5 -3.4 42.4 -3.4Q41.5 -3.4 40.8 -3.7Q40.2 -3.9 39.6 -4.7Q39 -5.4 38.4 -7L16.4 -60.6L20.5 -62.4L16 -9.9Q15.8 -7.8 16.8 -6.8Q17.9 -5.7 19.8 -5L22.5 -4.1Q23.3 -3.8 23.8 -3.3Q24.2 -2.9 24.2 -2.1Q24.2 -1.2 23.5 -0.6Q22.8 -0 21.4 -0L5.3 -0Q3.9 -0 3.2 -0.6Q2.5 -1.2 2.5 -2.1Q2.5 -3.1 3.1 -3.5Q3.7 -4 4.7 -4.4L7 -5.1Q8.7 -5.7 9.7 -6.8Q10.7 -7.9 10.8 -9.9L15.2 -60.2Q15.3 -62.3 14.6 -63.5Q13.9 -64.6 12.2 -65L9.6 -65.6Q8.5 -66 7.9 -66.5Q7.4 -67 7.4 -68Q7.4 -70 10.3 -70L23.3 -70Q25.2 -70 26.4 -69.3Q27.6 -68.5 28.5 -66.2Z"),
        "R": (73.3, "M66.1 -46.1Q66.1 -41.2 63.9 -37.3Q61.8 -33.4 57.8 -30.8Q53.9 -28.2 48.5 -27.2Q46.6 -26.8 45 -26.5Q43.4 -26.1 41.8 -25.9Q40.1 -25.6 38.2 -25.6Q35 -25.6 32.1 -26Q29.2 -26.5 26.8 -27.3Q24.5 -28.1 22.7 -29.3L23 -33.4Q24.5 -32.4 26.5 -31.6Q28.5 -30.9 30.9 -30.5Q33.4 -30.1 35.9 -30.1Q43.5 -30.1 47.7 -34.2Q52 -38.2 52 -46Q52 -51.7 49.5 -56.2Q47 -60.7 42.4 -63.3Q37.8 -65.8 31.5 -65.8L26.5 -65.8L26.5 -7.8Q26.5 -6.7 27.1 -6Q27.7 -5.3 28.8 -5L32.7 -4.4Q33.9 -4 34.3 -3.4Q34.7 -2.9 34.7 -2.1Q34.7 -0 32 -0L8.1 -0Q6.7 -0 6 -0.6Q5.4 -1.2 5.4 -2.1Q5.4 -3.8 7.4 -4.4L10.5 -5Q11.7 -5.3 12.3 -6Q13 -6.7 13 -7.8L13 -62.3Q13 -63.4 12.3 -64.1Q11.7 -64.8 10.5 -65.1L7.4 -65.7Q5.4 -66.3 5.4 -68Q5.4 -69 6 -69.5Q6.7 -70 8.1 -70L32 -70Q43 -70 50.6 -66.9Q58.2 -63.9 62.1 -58.5Q66.1 -53.1 66.1 -46.1ZM38.6 -27.5L52 -29L65.4 -7.9Q66.3 -6.5 67.3 -5.7Q68.4 -4.9 70.1 -4.4Q71.7 -4 72.3 -3.4Q72.9 -2.9 72.9 -2.1Q72.9 -1.2 72.2 -0.6Q71.5 -0 70.1 -0L49.6 -0Q47 -0 47 -2.1Q47 -2.7 47.3 -3.1Q47.7 -3.5 48.4 -3.8L50.1 -4.2Q51.2 -4.6 51.3 -5.3Q51.5 -6 50.8 -7.3Z"),
        "S": (60, "M32.8 1.6Q28.5 1.6 25.5 0.5Q22.4 -0.5 20.5 -1.5Q18.6 -2.6 17.7 -2.6Q16.8 -2.6 16.2 -1.9Q15.7 -1.3 15.2 -0.5Q14.7 0.4 14.1 1Q13.5 1.7 12.6 1.7Q11.7 1.7 11.1 1.1Q10.5 0.5 10.2 -0.9L6.7 -16.9Q6.5 -17.9 6.9 -18.6Q7.3 -19.4 8.3 -19.7Q9.4 -20.1 10.2 -19.6Q11.1 -19.2 11.6 -18.1Q14.4 -12.6 17.6 -9.3Q20.9 -6 24.6 -4.5Q28.2 -3.1 32 -3.1Q37.3 -3.1 40.4 -5.9Q43.5 -8.8 43.5 -13.4Q43.5 -16.4 42.1 -18.9Q40.8 -21.4 36.9 -23.7Q33.1 -26 25.7 -28.5Q18.2 -31 13.6 -34.2Q9 -37.4 7 -41.6Q5 -45.9 5 -51.4Q5 -57.4 7.8 -61.9Q10.6 -66.4 15.7 -68.9Q20.8 -71.4 27.5 -71.4Q32.1 -71.4 35.1 -70.4Q38.1 -69.4 39.9 -68.4Q41.8 -67.4 43 -67.4Q44.1 -67.4 44.6 -68.4Q45.1 -69.4 45.6 -70.4Q46.2 -71.5 47.5 -71.5Q48.6 -71.5 49.2 -70.8Q49.8 -70.2 50.3 -68.5L55.1 -52.2Q55.4 -51 55 -50.1Q54.6 -49.2 53.6 -48.8Q52.5 -48.5 51.7 -48.9Q50.9 -49.3 50.3 -50.4Q47.3 -56.5 43.8 -60.1Q40.3 -63.7 36.5 -65.2Q32.7 -66.8 28.8 -66.8Q23.4 -66.8 20.1 -63.6Q16.9 -60.5 16.9 -55.5Q16.9 -52.5 18.3 -49.9Q19.7 -47.3 23.4 -44.9Q27.2 -42.5 34.2 -39.9Q42 -37 46.5 -33.8Q51.1 -30.7 53 -26.7Q55 -22.8 55 -17.7Q55 -12.4 52.4 -8Q49.8 -3.7 44.8 -1.1Q39.9 1.6 32.8 1.6Z"),
        "V": (71, "M48.4 -68Q48.4 -69 49.1 -69.5Q49.8 -70 51.2 -70L67.1 -70Q68.6 -70 69.2 -69.5Q69.9 -69 69.9 -68.1Q69.9 -67.3 69.4 -66.8Q69 -66.4 67.9 -65.9L65.9 -65.2Q64.4 -64.6 63.4 -63.3Q62.4 -62.1 61.5 -59.3L44.3 -9.2Q43.8 -7.6 43.5 -6.6Q43.3 -5.6 43.3 -4.5L43.3 -2.3Q43.3 -1.2 42.6 -0.6Q42 -0 41 -0L30.2 -0Q29.1 -0 28.5 -0.6Q27.9 -1.2 27.9 -2.4L27.9 -4.6Q27.9 -5.4 27.7 -6.3Q27.4 -7.2 27 -8.4L8.2 -62Q7.7 -63.5 7.1 -64.1Q6.5 -64.8 5.4 -65.2L3.4 -65.8Q1.5 -66.5 1.5 -68Q1.5 -69 2.2 -69.5Q2.9 -70 4.4 -70L27 -70Q28.5 -70 29.1 -69.5Q29.8 -69 29.8 -68Q29.8 -67.2 29.3 -66.7Q28.8 -66.3 27.8 -65.9L24.1 -65.2Q22.8 -64.8 22.5 -64Q22.2 -63.1 22.9 -61.1L41.6 -7.5L37.2 -4.5L56.2 -59.6Q57 -62 56.5 -63.2Q56 -64.5 53.7 -65.3L50.4 -65.9Q49.5 -66.3 48.9 -66.7Q48.4 -67.2 48.4 -68Z"),
    ]
}

/// One quiet line that opens the website.
struct BrandCredit: View {
    @State private var isOver = false
    var body: some View {
        Button { NSWorkspace.shared.open(Brand.site) } label: {
            HStack(spacing: 5) {
                Text("\(Brand.credit) \(Brand.name)")
                Image(systemName: "arrow.up.right").font(.system(size: 8, weight: .semibold))
            }
            .font(.system(size: 11)).foregroundStyle(isOver ? .secondary : .tertiary).contentShape(.rect)
        }
        .buttonStyle(.plain).onHover { isOver = $0 }.padding(.leading, 8)
        .accessibilityHint("Opens the \(Brand.name) website")
    }
}
