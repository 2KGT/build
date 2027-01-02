import CoreGraphics
import Foundation

enum DomainPopup {
    static let tlds = [".com", ".vn", ".com.vn", ".net", ".org", ".edu"]

    static func choices(kind: KeyboardView.InputKind, key title: String, lettersPlane: Bool) -> [String] {
        guard lettersPlane else { return [] }
        switch kind {
        case .search: return title == "." ? tlds : []
        case .url: return title == "." ? tlds : []
        case .email: return title == "." ? tlds : []
        default: return []
        }
    }

    struct Layout: Equatable {
        let originX: CGFloat
        let itemWidth: CGFloat
        let count: Int
        let mirrored: Bool
        var perRow: Int
        var rowHeight: CGFloat = 0

        init(originX: CGFloat, itemWidth: CGFloat, count: Int, mirrored: Bool,
             perRow: Int? = nil, rowHeight: CGFloat = 0) {
            self.originX = originX; self.itemWidth = itemWidth; self.count = count
            self.mirrored = mirrored; self.perRow = perRow ?? count; self.rowHeight = rowHeight
        }

        var width: CGFloat { itemWidth * CGFloat(perRow) }
        var rows: Int { perRow > 0 ? (count + perRow - 1) / perRow : 0 }
        func rowOf(_ index: Int) -> Int { perRow > 0 ? index / perRow : 0 }

        func slotMinX(_ index: Int) -> CGFloat {
            let col = perRow > 0 ? index % perRow : 0
            let slot = mirrored ? perRow - 1 - col : col
            return originX + CGFloat(slot) * itemWidth
        }
    }

    static func layout(keyMidX: CGFloat, itemWidth: CGFloat, count: Int,
                       containerWidth: CGFloat, margin: CGFloat = 2,
                       rowHeight: CGFloat = 0, maxRows: Int = 2) -> Layout {
        let avail = max(containerWidth - 2 * margin, 1)
        let oneW = min(itemWidth, avail / CGFloat(max(count, 1)))
        let one = place(keyMidX: keyMidX, w: oneW, count: count, perRow: count,
                        containerWidth: containerWidth, margin: margin, rowHeight: rowHeight)
        guard maxRows >= 2, count >= 2 else { return one.layout }
        let crowded = itemWidth * CGFloat(count) > avail || one.shift > oneW / 2
        guard crowded else { return one.layout }
        let perRow = (count + 1) / 2
        return place(keyMidX: keyMidX, w: min(itemWidth, avail / CGFloat(perRow)), count: count, perRow: perRow,
                     containerWidth: containerWidth, margin: margin, rowHeight: rowHeight).layout
    }

    private static func place(keyMidX: CGFloat, w: CGFloat, count: Int, perRow: Int,
                              containerWidth: CGFloat, margin: CGFloat,
                              rowHeight: CGFloat) -> (layout: Layout, shift: CGFloat) {
        let rowW = w * CGFloat(perRow)
        let rightFits = keyMidX - w / 2 + rowW <= containerWidth - margin
        let leftFits = keyMidX + w / 2 - rowW >= margin
        let roomRight = containerWidth - margin - (keyMidX - w / 2)
        let roomLeft = keyMidX + w / 2 - margin
        let mirrored = !rightFits && (leftFits || roomLeft > roomRight)
        let raw = mirrored ? keyMidX + w / 2 - rowW : keyMidX - w / 2
        let x = min(max(raw, margin), max(margin, containerWidth - margin - rowW))
        return (Layout(originX: x, itemWidth: w, count: count, mirrored: mirrored,
                       perRow: perRow, rowHeight: rowHeight), abs(x - raw))
    }

    static let cancelSlackX: CGFloat = 30
    static let cancelSlackY: CGFloat = 40
    static let engageDistance: CGFloat = 8

    static func dragOffset(startX: CGFloat, layout l: Layout) -> CGFloat {
        let half = l.itemWidth / 2
        return min(max(l.slotMinX(0) + half - startX, -half), half)
    }

    static func index(at p: CGPoint, layout l: Layout, top: CGFloat, bottom: CGFloat) -> Int? {
        guard l.count > 0, l.perRow > 0,
              p.x >= l.originX - cancelSlackX, p.x <= l.originX + l.width + cancelSlackX,
              p.y >= top - cancelSlackY, p.y <= bottom + cancelSlackY else { return nil }
        let slot = min(max(Int(((p.x - l.originX) / l.itemWidth).rounded(.down)), 0), l.perRow - 1)
        let col = l.mirrored ? l.perRow - 1 - slot : slot
        let row = l.rows > 1 && p.y < top + l.rowHeight ? 1 : 0
        return min(row * l.perRow + col, l.count - 1)
    }

    struct Track: Equatable {
        let layout: Layout
        let top: CGFloat
        let bottom: CGFloat
        let start: CGPoint
        let dx: CGFloat
        private(set) var engaged = false
        private(set) var selection: Int?

        init(layout: Layout, top: CGFloat, bottom: CGFloat, start: CGPoint) {
            self.layout = layout; self.top = top; self.bottom = bottom; self.start = start
            dx = DomainPopup.dragOffset(startX: start.x, layout: layout)
            selection = DomainPopup.index(at: CGPoint(x: start.x + dx, y: start.y), layout: layout,
                                          top: top, bottom: bottom) != nil ? 0 : nil
        }

        @discardableResult
        mutating func move(to p: CGPoint) -> Bool {
            if !engaged, hypot(p.x - start.x, p.y - start.y) < DomainPopup.engageDistance { return false }
            engaged = true
            let s = DomainPopup.index(at: CGPoint(x: p.x + dx, y: p.y), layout: layout, top: top, bottom: bottom)
            guard s != selection else { return false }
            selection = s
            return true
        }
    }
}

enum EmailDomains {
    static let providers = ["gmail.com", "icloud.com", "yahoo.com", "outlook.com"]

    struct Chip: Equatable {
        let label: String
        let insert: String
    }

    static func chips(before: String, limit: Int = 3) -> [Chip] {
        guard limit > 0, let at = before.lastIndex(of: "@") else { return [] }
        let partial = before[before.index(after: at)...]
        guard partial.count < 12,
              partial.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") })
        else { return [] }
        let local = before[..<at].reversed().prefix { !$0.isWhitespace && $0 != "," && $0 != ";" && $0 != "<" }
        guard !local.isEmpty, !local.contains("@") else { return [] }
        let p = partial.lowercased()
        return Array(providers.lazy
            .filter { $0.hasPrefix(p) && $0 != p }
            .prefix(limit)
            .map { Chip(label: "@" + $0, insert: String($0.dropFirst(p.count))) })
    }
}

enum URLChips {
    typealias Chip = EmailDomains.Chip
    static let https = "https://", www = "www.", tlds = [".com", ".vn"]

    static func chips(before: String, after: String) -> [Chip] {
        if before.isEmpty && after.isEmpty {
            return [Chip(label: https, insert: https), Chip(label: www, insert: www),
                    Chip(label: tlds[0], insert: tlds[0])]
        }
        let token = before.reversed().prefix { !$0.isWhitespace }.reversed()
        var host = Substring(String(token))
        if let r = host.range(of: "://") { host = host[r.upperBound...] }
        if host.isEmpty {
            return [Chip(label: www, insert: www)] + tlds.map { Chip(label: $0, insert: $0) }
        }
        guard !host.contains("/") else { return [] }
        let h = host.lowercased()
        if tlds.contains(where: { h.hasSuffix($0) }) || h == "www." { return [] }
        return tlds.map { t in Chip(label: t, insert: h.hasSuffix(".") ? String(t.dropFirst()) : t) }
    }
}
