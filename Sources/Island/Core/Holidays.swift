// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

enum Holiday: String, CaseIterable, Identifiable {
    case newYear, valentine, ramadan, eidFitr, easter, orthodoxEaster, eidAdha, halloween, christmas
    var id: String { rawValue }

    var name: String {
        switch self {
        case .newYear: "New Year"
        case .valentine: "Valentine's Day"
        case .ramadan: "Ramadan"
        case .eidFitr: "Eid al-Fitr"
        case .easter: "Easter"
        case .orthodoxEaster: "Orthodox Easter"
        case .eidAdha: "Eid al-Adha"
        case .halloween: "Halloween"
        case .christmas: "Christmas"
        }
    }
    var detail: String {
        switch self {
        case .newYear: "Fireworks over the city until the year turns"
        case .valentine: "Hearts in the air, and Cupid at work"
        case .ramadan: "Lanterns over the old city, and a caravan"
        case .eidFitr: "Fireworks, balloons and a Ferris wheel"
        case .easter: "A spring meadow with a bunny and its eggs"
        case .orthodoxEaster: "A white church, candles and red eggs"
        case .eidAdha: "Sheep and camels in the dunes"
        case .halloween: "A haunted house, ghosts and a witch"
        case .christmas: "Snow, a snowmobile, and Santa on his way"
        }
    }
    var icon: String {
        switch self {
        case .newYear: "fireworks"
        case .valentine: "heart.fill"
        case .ramadan: "moon.stars.fill"
        case .eidFitr, .eidAdha: "moon.fill"
        case .easter, .orthodoxEaster: "oval.portrait.fill"
        case .halloween: "theatermasks.fill"
        case .christmas: "tree.fill"
        }
    }
    var tint: Color {
        switch self {
        case .newYear: .yellow
        case .valentine: .pink
        case .ramadan: .indigo
        case .eidFitr, .eidAdha: .teal
        case .easter, .orthodoxEaster: .mint
        case .halloween: .orange
        case .christmas: .green
        }
    }

    /// First and last day in the given year of the everyday calendar. An Islamic date can fall twice in one, so this is a list.
    func dates(in year: Int) -> [DateInterval] {
        let g = Calendar(identifier: .gregorian)
        func day(_ m: Int, _ d: Int, _ y: Int = year) -> Date { g.date(from: DateComponents(year: y, month: m, day: d))! }
        func span(_ start: Date, _ days: Int) -> DateInterval {
            // Noon first: where clocks change at midnight, that day has no 00:00 to count from.
            let noon = start.addingTimeInterval(12 * 3600)
            return DateInterval(start: g.startOfDay(for: noon), end: g.startOfDay(for: g.date(byAdding: .day, value: days, to: noon)!))
        }
        func islamic(_ m: Int, _ d: Int, _ days: Int?) -> [DateInterval] {
            // The calendar Saudi Arabia publishes. A local moon sighting can differ by a day.
            var h = Calendar(identifier: .islamicUmmAlQura); h.timeZone = g.timeZone
            let y = h.component(.year, from: day(1, 1))
            return (y...y + 1).compactMap { y in
                guard let s = h.date(from: DateComponents(year: y, month: m, day: d)), g.component(.year, from: s) == year else { return nil }
                return span(s, days ?? h.range(of: .day, in: .month, for: s)!.count)
            }
        }
        switch self {
        case .newYear: return [span(day(12, 31), 2)]
        case .valentine: return [span(day(2, 14), 1)]
        case .halloween: return [span(day(10, 31), 1)]
        case .christmas: return [span(day(12, 24), 3)]
        case .ramadan: return islamic(9, 1, nil)
        case .eidFitr: return islamic(10, 1, 3)
        case .eidAdha: return islamic(12, 10, 4)
        case .easter:
            // Anonymous Gregorian algorithm. Friday to Monday.
            let a = year % 19, b = year / 100, c = year % 100
            let h = (19 * a + b - b / 4 - (b - (b + 8) / 25 + 1) / 3 + 15) % 30
            let l = (32 + 2 * (b % 4) + 2 * (c / 4) - h - c % 4) % 7
            let n = h + l - 7 * ((a + 11 * h + 22 * l) / 451) + 114
            return [span(g.date(byAdding: .day, value: -2, to: day(n / 31, n % 31 + 1))!, 4)]
        case .orthodoxEaster:
            // Julian date, moved to today's calendar. The 13 days hold until 2100.
            let d = (19 * (year % 19) + 15) % 30, e = (2 * (year % 4) + 4 * (year % 7) - d + 34) % 7, n = d + e + 114
            return [span(g.date(byAdding: .day, value: 11, to: day(n / 31, n % 31 + 1))!, 4)]
        }
    }

    func isOn(_ date: Date) -> Bool {
        let y = Calendar(identifier: .gregorian).component(.year, from: date)
        return [y - 1, y].flatMap(dates).contains { $0.start <= date && date < $0.end }
    }
    func next(after date: Date) -> DateInterval? {
        let y = Calendar(identifier: .gregorian).component(.year, from: date)
        return [y - 1, y, y + 1, y + 2].flatMap(dates).filter { $0.end > date }.min { $0.start < $1.start }
    }
    /// The short ones win when two overlap, such as Easter inside Ramadan.
    static func current(on date: Date, from chosen: Set<Holiday>) -> Holiday? {
        allCases.filter { chosen.contains($0) && $0.isOn(date) }.min { a, _ in a != .ramadan }
    }
}

enum Shapes {
    static func heart(_ r: CGRect) -> CGPath {
        let p = CGMutablePath()
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        p.move(to: at(0.5, 0.96))
        p.addCurve(to: at(0, 0.32), control1: at(0.2, 0.74), control2: at(0, 0.56))
        p.addCurve(to: at(0.5, 0.24), control1: at(0, -0.04), control2: at(0.4, -0.04))
        p.addCurve(to: at(1, 0.32), control1: at(0.6, -0.04), control2: at(1, -0.04))
        p.addCurve(to: at(0.5, 0.96), control1: at(1, 0.56), control2: at(0.8, 0.74))
        return p
    }
    static func star(_ c: CGPoint, _ r: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: (0..<10).map { i in
            let a = CGFloat(i) * .pi / 5 - .pi / 2, d = i % 2 == 0 ? r : r * 0.44
            return CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d)
        })
        p.closeSubpath()
        return p
    }
    static func crescent(_ c: CGPoint, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r), transform: nil)
            .subtracting(CGPath(ellipseIn: CGRect(x: c.x - r * 0.38, y: c.y - r * 1.02, width: 1.72 * r, height: 1.72 * r), transform: nil))
    }
}
