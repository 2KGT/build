import UIKit

enum KeyEffectPreviewScript {
    static let emoji = "😂"
    static let glyph = "ế"
    static let tone: ToneFx = .sac
    static func keyword(tap: Int) -> KeywordKind { tap % 2 == 1 ? .tet : .love }
    static func burst(_ e: KeyEffect) -> Int {
        switch e {
        case .combo, .shake, .sea, .dancefloor, .ice: return ComboMeter.thresholds[2]   // Đá: gõ dồn ⇒ sữa xoáy
        case .reps: return RepsFx.perSet      // Rep: đủ một hiệp ⇒ huy hiệu SET 1 ✓ + nhãn "+1 rep 💪" (gõ dồn)
        default: return 1
        }
    }
    static func burst(_ e: KeyEffect, zodiac: ZodiacSign) -> Int {
        e == .constellation ? zodiac.constellation.stars.count : burst(e)
    }
    static func pride(tap: Int) -> Bool { tap % 2 == 1 }
    static func beat(_ e: KeyEffect, tap: Int) -> Bool { e == .dancefloor && tap % 2 == 0 }
    static func beastMode(tap: Int) -> Bool { tap % 2 == 1 }
    static func ghostKeys(_ e: KeyEffect) -> Bool { e == .dancefloor }
    static func spaceBar(in b: CGRect) -> CGRect {
        CGRect(x: b.minX + 6, y: b.maxY - 10, width: max(b.width * 0.3 - 6, 1), height: 8)
    }
    static func tokenTarget(in b: CGRect) -> CGPoint { CGPoint(x: b.midX, y: b.minY + 10) }
}

final class KeyEffectPreviewView: UIView {
    static let keySize = CGSize(width: 34, height: 42)
    private let key = UIView()
    private let label = UILabel()
    private var ghosts: [UIView] = []
    private var beat: BeatFlashView?
    private(set) var overlay: KeyEffectOverlay?
    private var effect: KeyEffect = .none
    private var lastPlay = 0
    private(set) var floater: KeyFloat?

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        key.layer.cornerRadius = 6
        key.isUserInteractionEnabled = false
        label.text = "V"
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 20)
        key.addSubview(label)
        addSubview(key)
        isUserInteractionEnabled = false
    }
    required init?(coder: NSCoder) { fatalError() }

    var keyFrame: CGRect { key.frame }

    func update(effect e: KeyEffect, palette: KeyboardPalette, play: Int, zodiac: ZodiacSign = .defaultValue,
                pride: PrideFlag = .defaultValue, themeParticles: ThemeParticles? = nil) {
        effect = e
        backgroundColor = palette.background?.ui ?? (palette.isDark ? UIColor(white: 0.16, alpha: 1)
                                                                    : UIColor(red: 0.82, green: 0.84, blue: 0.87, alpha: 1))
        key.backgroundColor = palette.keyFill.ui
        label.textColor = palette.keyInk.ui
        configureGhosts(e, fill: palette.keyFill.ui)
        configureBeat(e)
        overlay = KeyEffectOverlay.install(e, color: palette.accent.alpha(1).ui, keyFill: palette.keyFill.ui,
                                           dark: palette.isDark, in: self, keys: key, existing: overlay,
                                           themeFx: e == .theme ? ThemeFx(particles: themeParticles, keywords: nil) : nil)
        overlay?.laserOrigin = { [weak self] in self.map { KeyEffectPreviewScript.spaceBar(in: $0.bounds) } }
        overlay?.tokenTarget = { [weak self] in self.map { KeyEffectPreviewScript.tokenTarget(in: $0.bounds) } }
        overlay?.flashGate = beat?.gate
        if e != .float { floater?.halt(); floater = nil }
        overlay?.zodiacSign = zodiac
        overlay?.prideFlag = pride
        syncSpace()
        if play != lastPlay {
            lastPlay = play
            self.play(tap: play)
        }
    }

    func play(tap: Int) {
        layoutIfNeeded()
        syncSpace()
        guard let o = overlay, bounds.width > 0, bounds.height > 0 else { return }
        let k = key.frame
        if effect == .plasma {   // tia nối hai phím xa nhau
            o.emit(key: CGRect(x: bounds.width * 0.12, y: 12, width: 20, height: 20)); o.flush()
            o.emit(key: CGRect(x: bounds.width * 0.78, y: 18, width: 20, height: 20)); o.flush()
        }
        for _ in 1..<max(KeyEffectPreviewScript.burst(effect, zodiac: o.zodiacSign), 1) { o.emit(key: k); o.flush() }
        o.queueEmoji(KeyEffectPreviewScript.emoji)
        o.queueTone(KeyEffectPreviewScript.tone)
        o.queueKeyword(KeyEffectPreviewScript.keyword(tap: tap))
        o.queueLetter(KeyEffectPreviewScript.glyph)
        o.queueToken(KeyEffectPreviewScript.glyph)
        if KeyEffectPreviewScript.beastMode(tap: tap) { o.queueBeastMode() }
        if KeyEffectPreviewScript.pride(tap: tap) { o.queuePride() }
        if effect == .fishfeed {   // Cho cá ăn: thêm hai viên thức ăn rơi quanh phím mẫu
            o.emit(key: k.offsetBy(dx: -24, dy: -20)); o.flush()
            o.emit(key: k.offsetBy(dx: 24, dy: -24)); o.flush()
        }
        if effect == .goal { o.queueCheer() }   // Sút!: "Enter" sút bóng vào lưới + cụm cổ vũ (như vừa gõ "vô địch" + cách)
        o.markGlowGlyph(label.text, font: label.font)   // Phím sáng: chữ "V" của phím mẫu rực lên
        o.emit(key: k, isReturn: effect == .goal)
        o.flush()
        if KeyEffectPreviewScript.beat(effect, tap: tap) { beat?.kick() }
        if effect == .rain {   // Mưa: như đã gõ một lúc (mưa thưa bớt, đèn ấm sáng lên) + vài giọt rơi quanh ô
            o.previewRain(keys: 200)
            o.emit(key: CGRect(x: bounds.width * 0.18, y: 14, width: 20, height: 20)); o.flush()
            o.emit(key: CGRect(x: bounds.width * 0.8, y: 22, width: 20, height: 20)); o.flush()
        }
        if effect == .float {
            let f = floater ?? KeyFloat(target: self) { [weak self] v in v === self?.key }
            floater = f
            f.poke()
        }
    }

    private func syncSpace() {
        if let o = overlay { KeyEffectOverlay.match(o, to: self) }
        beat?.shareCoordinateSpace(with: self)
    }

    private func configureGhosts(_ e: KeyEffect, fill: UIColor) {
        let on = KeyEffectPreviewScript.ghostKeys(e)
        if on && ghosts.isEmpty {
            ghosts = (0..<5).map { _ in
                let g = UIView()
                g.layer.cornerRadius = 6
                g.isUserInteractionEnabled = false
                insertSubview(g, belowSubview: key)
                return g
            }
            setNeedsLayout()
        }
        for g in ghosts { g.isHidden = !on; g.backgroundColor = fill.withAlphaComponent(0.55) }
    }

    private func configureBeat(_ e: KeyEffect) {
        guard e == .dancefloor else {
            beat?.halt(); beat?.removeFromSuperview(); beat = nil
            return
        }
        let v = beat ?? BeatFlashView()
        if v.superview !== self { insertSubview(v, at: 0) }
        beat = v
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = Self.keySize.width, h = Self.keySize.height
        key.frame = CGRect(x: (bounds.width - w) / 2, y: bounds.height - h - 8, width: w, height: h)
        label.frame = key.bounds
        let cells = [(-1, 0), (1, 0), (-1, -1), (0, -1), (1, -1)]
        let u = CGFloat(DanceFloor.unit(w: Double(w), h: Double(h)))
        for (g, (i, j)) in zip(ghosts, cells) {
            let c = DanceFloor.center(i, j, cx: Double(key.frame.midX), cy: Double(key.frame.midY), w: Double(w), h: Double(h))
            let gw = i == 0 ? w : u
            g.frame = CGRect(x: c.x - Double(gw) / 2, y: c.y - Double(h) / 2, width: Double(gw), height: Double(h))
        }
        syncSpace()
    }
}
