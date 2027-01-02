import UIKit

enum KeyRowLayout {
    enum Width: Equatable {
        case fixed(CGFloat)
        case fraction(CGFloat)
        case units(CGFloat)
        case equal
        case flex
    }

    static func widths(_ items: [Width], rowWidth: CGFloat, inner: CGFloat, spacing: CGFloat,
                       ref: CGFloat?) -> [CGFloat] {
        var known: CGFloat = 0
        var equal = 0, flex = 0
        var unitsSum: CGFloat = 0
        for w in items {
            switch w {
            case .fixed(let v): known += v
            case .fraction(let f): known += f * rowWidth
            case .units(let u): unitsSum += u
            case .equal: equal += 1
            case .flex: flex += 1
            }
        }
        let free = inner - spacing - known
        let r: CGFloat = ref ?? (equal == 0 && flex == 0 && unitsSum > 0 ? free / unitsSum : 0)
        let rest = free - unitsSum * r
        let share: CGFloat = equal > 0 ? rest / CGFloat(equal) : 0
        let flexShare: CGFloat = equal == 0 && flex > 0 ? rest / CGFloat(flex) : 0
        return items.map { w in
            switch w {
            case .fixed(let v): return v
            case .fraction(let f): return f * rowWidth
            case .units(let u): return u * r
            case .equal: return share
            case .flex: return flexShare
            }
        }
    }

    static func anchorWidth(_ items: [Width], rowWidth: CGFloat, inner: CGFloat, spacing: CGFloat) -> CGFloat {
        let w = widths(items, rowWidth: rowWidth, inner: inner, spacing: spacing, ref: nil)
        for (i, it) in items.enumerated() {
            switch it {
            case .equal: return w[i]
            case .units(let u) where u > 0: return w[i] / u
            default: continue
            }
        }
        return 0
    }

    static func proportional(intrinsic: [CGFloat], group: [Int], minimum: [CGFloat],
                             inner: CGFloat, spacing: CGFloat) -> [CGFloat] {
        let n = intrinsic.count
        guard n > 0 else { return [] }
        let total = intrinsic.reduce(0, +) + spacing
        var chosen: [Int: CGFloat] = [:]
        let groups = Array(Set(group))
        func count(_ g: Int) -> Int { group.filter { $0 == g }.count }
        func minOf(_ g: Int) -> CGFloat { zip(group, minimum).filter { $0.0 == g }.map(\.1).max() ?? 0 }
        var remaining = inner - spacing
        for i in 0..<n {
            let g = group[i]
            guard chosen[g] == nil else { continue }
            let others = groups.filter { $0 != g && chosen[$0] == nil }
            let c = CGFloat(count(g))
            if others.isEmpty {
                chosen[g] = max(remaining / c, 0)
                remaining = 0
                break
            }
            let want = total > 0 ? intrinsic[i] / total * inner : 0
            let reserve = others.reduce(CGFloat(0)) { $0 + minOf($1) * CGFloat(count($1)) }
            let hi = (remaining - reserve) / c
            let w = max(min(want, hi), minOf(g))
            chosen[g] = w
            remaining -= w * c
        }
        return group.map { chosen[$0] ?? 0 }
    }

    enum Heights: Equatable {
        case equal
        case ref(numberRow: NumberRow?, trim: CGFloat)
        struct NumberRow: Equatable { var multiplier: CGFloat; var constant: CGFloat }
    }

    static func heights(total: CGFloat, count n: Int, spec: Heights, header: CGFloat?) -> [CGFloat] {
        guard n > 0 else { return header.map { [$0] } ?? [] }
        let h = total - (header ?? 0)
        var out: [CGFloat] = header.map { [$0] } ?? []
        switch spec {
        case .equal:
            out += Array(repeating: h / CGFloat(n), count: n)
        case .ref(let num, let trim):
            if let num, n >= 2 {
                let r = (h - num.constant + trim) / (num.multiplier + CGFloat(n - 1))
                out.append(num.multiplier * r + num.constant)
                out += Array(repeating: r, count: n - 2)
                out.append(r - trim)
            } else {
                let r = (h + trim) / CGFloat(n)
                out += Array(repeating: r, count: n - 1)
                out.append(r - trim)
            }
        }
        return out
    }

    static let absorbMax: CGFloat = 60   // = HostOversize.threshold

    static func oversizeShift(viewHeight: CGFloat, requested: CGFloat, scale: CGFloat) -> CGFloat {
        guard requested > 0 else { return 0 }
        let s = max(viewHeight - requested - absorbMax, 0)
        let k = max(scale, 1)
        return (s * k).rounded(.down) / k
    }

    static func rowsArea(viewHeight: CGFloat, bottomInset: CGFloat, top: CGFloat, rows: CGFloat,
                         minTop: CGFloat) -> (top: CGFloat, height: CGFloat) {
        let b = viewHeight - bottomInset
        let upper = max(min(rows + absorbMax, b, b - minTop), 0)
        let lower = min(rows, upper)
        let h = min(max(b - top, lower), upper)
        return (b - h, h)
    }

    static func px(_ v: CGFloat, _ scale: CGFloat) -> CGFloat {
        let t = v * scale
        let f = t.rounded(.down)
        if abs(t - f - 0.5) < 1e-4 { return (f + 1) / scale }
        return t.rounded() / scale
    }

    static func rounded(x0: CGFloat, x1: CGFloat, y0: CGFloat, y1: CGFloat, scale: CGFloat) -> CGRect {
        let a = px(x0, scale), b = px(x1, scale), c = px(y0, scale), d = px(y1, scale)
        return CGRect(x: a, y: c, width: max(b - a, 0), height: max(d - c, 0))
    }
}

final class KeySpacer: UIView {
    var rowWidth: KeyRowLayout.Width
    init(_ w: KeyRowLayout.Width) {
        rowWidth = w
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class KeyRow: UIView {
    private(set) var arrangedSubviews: [UIView] = []
    var spacing: CGFloat { didSet { if spacing != oldValue { setNeedsLayout() } } }
    var margins: UIEdgeInsets { didSet { if margins != oldValue { setNeedsLayout() } } }
    private var customSpacing: [ObjectIdentifier: CGFloat] = [:]
    private var rules: [ObjectIdentifier: KeyRowLayout.Width] = [:]
    weak var anchor: KeyRow?
    var proportional: (intrinsic: (UIView) -> CGFloat, group: (UIView) -> Int, minimum: (UIView) -> CGFloat)?
    var rowWidth: KeyRowLayout.Width = .flex
    var exactFrame: CGRect?
    var roundedOrigin: CGPoint = .zero

    init(_ views: [UIView], spacing: CGFloat, margins: UIEdgeInsets) {
        self.spacing = spacing
        self.margins = margins
        super.init(frame: .zero)
        insetsLayoutMarginsFromSafeArea = false   // không dùng layoutMargins; safe area chỉ qua safeBottom
        isMultipleTouchEnabled = true
        for v in views { addArrangedSubview(v) }
    }
    required init?(coder: NSCoder) { fatalError() }

    func addArrangedSubview(_ v: UIView) {
        arrangedSubviews.append(v)
        addSubview(v)
        setNeedsLayout()
    }
    func setCustomSpacing(_ s: CGFloat, after v: UIView) {
        customSpacing[ObjectIdentifier(v)] = s
        setNeedsLayout()
    }
    func setWidth(_ w: KeyRowLayout.Width, for v: UIView) {
        rules[ObjectIdentifier(v)] = w
        setNeedsLayout()
    }
    func width(for v: UIView) -> KeyRowLayout.Width {
        if let r = rules[ObjectIdentifier(v)] { return r }
        if let s = v as? KeySpacer { return s.rowWidth }
        if let r = v as? KeyRow { return r.rowWidth }
        if let b = v as? KeyboardView.KeyButton { return b.rowWidth ?? (b.isSpecial ? .flex : .equal) }
        return .flex
    }
    override func willRemoveSubview(_ subview: UIView) {
        super.willRemoveSubview(subview)
        if let i = arrangedSubviews.firstIndex(where: { $0 === subview }) { arrangedSubviews.remove(at: i) }
    }

    private var visible: [UIView] { arrangedSubviews.filter { !$0.isHidden } }
    private var spacings: [CGFloat] {
        let v = visible
        guard v.count > 1 else { return [] }
        return v.dropLast().map { customSpacing[ObjectIdentifier($0)] ?? spacing }
    }

    func anchorWidth(rowWidth w: CGFloat) -> CGFloat {
        KeyRowLayout.anchorWidth(visible.map(width(for:)), rowWidth: w,
                                 inner: w - margins.left - margins.right, spacing: spacings.reduce(0, +))
    }

    func itemWidths(rowWidth w: CGFloat) -> [CGFloat] {
        let views = visible
        let gaps = spacings.reduce(0, +)
        let inner = w - margins.left - margins.right
        if let p = proportional {
            return KeyRowLayout.proportional(intrinsic: views.map(p.intrinsic), group: views.map(p.group),
                                             minimum: views.map(p.minimum), inner: inner, spacing: gaps)
        }
        let rules = views.map(width(for:))
        let ref: CGFloat? = anchor.flatMap { $0 === self ? nil : $0.anchorWidth(rowWidth: w) }
        return KeyRowLayout.widths(rules, rowWidth: w, inner: inner, spacing: gaps, ref: ref)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutItems()
    }

    private var scale: CGFloat {
        let s = traitCollection.displayScale
        return s > 0 ? s : UIScreen.main.scale
    }

    func layoutItems() {
        let ex = exactFrame ?? CGRect(origin: roundedOrigin, size: bounds.size)
        let views = visible
        guard !views.isEmpty else { return }
        let ws = itemWidths(rowWidth: ex.width)
        let k = scale
        let y0 = ex.minY + margins.top, y1 = ex.maxY - margins.bottom
        var x = ex.minX + margins.left
        for (i, v) in views.enumerated() {
            let w = ws[i]
            let r = KeyRowLayout.rounded(x0: x, x1: x + w, y0: y0, y1: max(y1, y0), scale: k)
            let f = r.offsetBy(dx: -roundedOrigin.x, dy: -roundedOrigin.y)
            let exact = CGRect(x: x, y: y0, width: w, height: max(y1 - y0, 0))
            if let row = v as? KeyRow {
                if row.exactFrame != exact || row.roundedOrigin != r.origin {
                    row.exactFrame = exact; row.roundedOrigin = r.origin; row.setNeedsLayout()
                }
            } else if let b = v as? KeyboardView.KeyButton, b.exactFrame != exact || b.roundedOrigin != r.origin {
                b.exactFrame = exact; b.roundedOrigin = r.origin
                if b.hasOverlays { b.setNeedsLayout() }
            }
            if v.frame != f { v.frame = f }
            x += w + (customSpacing[ObjectIdentifier(v)] ?? spacing)
        }
    }
}

final class KeyGridView: UIView {
    enum Mode { case grid, stack }
    private(set) var mode: Mode = .grid
    private var rows: [UIView] = []
    private var legacyStack: UIStackView?
    var heights: KeyRowLayout.Heights = .equal { didSet { if heights != oldValue { setNeedsLayout() } } }
    var headerHeight: CGFloat? { didSet { if headerHeight != oldValue { setNeedsLayout() } } }
    var exactFrame: CGRect = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func setMode(_ m: Mode) {
        guard m != mode else { return }
        mode = m
        if m == .stack {
            let s = legacyStack ?? {
                let s = UIStackView()
                s.axis = .vertical
                s.distribution = .fillEqually
                s.spacing = 0
                s.isMultipleTouchEnabled = true
                s.frame = bounds
                s.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                legacyStack = s
                return s
            }()
            if s.superview !== self { addSubview(s) }
        } else {
            legacyStack?.removeFromSuperview()
        }
        setNeedsLayout()
    }

    var arrangedSubviews: [UIView] { mode == .grid ? rows : (legacyStack?.arrangedSubviews ?? []) }
    var distribution: UIStackView.Distribution {
        get { legacyStack?.distribution ?? .fillEqually }
        set { legacyStack?.distribution = newValue }
    }
    func addArrangedSubview(_ v: UIView) {
        if mode == .grid { rows.append(v); addSubview(v); setNeedsLayout() }
        else { legacyStack?.addArrangedSubview(v) }
    }
    func insertArrangedSubview(_ v: UIView, at i: Int) {
        if mode == .grid { rows.insert(v, at: min(i, rows.count)); addSubview(v); setNeedsLayout() }
        else { legacyStack?.insertArrangedSubview(v, at: i) }
    }
    override func willRemoveSubview(_ subview: UIView) {
        super.willRemoveSubview(subview)
        if let i = rows.firstIndex(where: { $0 === subview }) { rows.remove(at: i) }
    }

    private var scale: CGFloat {
        let s = traitCollection.displayScale
        return s > 0 ? s : UIScreen.main.scale
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if mode == .stack {
            if let s = legacyStack, s.frame != bounds { s.frame = bounds }
            return
        }
        layoutRows()
    }

    func layoutRows() {
        guard !rows.isEmpty else { return }
        let ex = exactFrame
        let origin = frame.origin
        let n = rows.count - (headerHeight == nil ? 0 : 1)
        let hs = KeyRowLayout.heights(total: ex.height, count: max(n, 0), spec: heights, header: headerHeight)
        var y = ex.minY
        let k = scale
        for (i, v) in rows.enumerated() where i < hs.count {
            let h = hs[i]
            let r = KeyRowLayout.rounded(x0: ex.minX, x1: ex.maxX, y0: y, y1: y + h, scale: k)
            let f = r.offsetBy(dx: -origin.x, dy: -origin.y)
            if let row = v as? KeyRow {
                let exact = CGRect(x: ex.minX, y: y, width: ex.width, height: h)
                if row.exactFrame != exact || row.roundedOrigin != r.origin {
                    row.exactFrame = exact; row.roundedOrigin = r.origin; row.setNeedsLayout()
                }
            }
            if v.frame != f { v.frame = f }
            y += h
        }
    }
}
