import UIKit

/// Nhân vật ở góc phải vươn "tay" tới phím vừa gõ, để lại dấu mờ dần.
enum TypingBuddyFx {
    private static let tag = 0x0CA7
    private static var defaults: UserDefaults? { UserDefaults(suiteName: AppFlavor.appGroup) }

    static var replacesBuddy: Bool {
        let m = TypingMascot.current(defaults)
        return m != .off && m != .buddy
    }

    private static var lively: Bool {
        !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }
    private static var taps = 0

    /// Nhảy, lắc lư hoặc phồng lên, đổi ngẫu nhiên cho đỡ đơn điệu.
    private static func react(_ view: UIView) {
        let moves: [(String, [CGFloat])] = [
            ("transform.translation.y", [0, -7, 2, 0]),
            ("transform.rotation.z", [0, -0.3, 0.3, 0]),
            ("transform.scale", [1, 1.3, 0.9, 1]),
        ]
        let move = moves.randomElement()!
        let a = CAKeyframeAnimation(keyPath: move.0)
        a.values = move.1
        a.duration = 0.3
        view.layer.add(a, forKey: "react")
    }

    /// Cứ vài phím lại bắn một emoji bay lên.
    private static func sparkle(_ emoji: String, at point: CGPoint, in host: UIView) {
        taps += 1
        guard taps % 3 == 0 else { return }
        let label = UILabel()
        label.text = emoji
        label.font = .systemFont(ofSize: 17)
        label.sizeToFit()
        label.center = point
        label.layer.zPosition = 1002
        label.isUserInteractionEnabled = false
        host.addSubview(label)
        UIView.animate(withDuration: 0.8, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: {
            label.center = CGPoint(x: point.x + .random(in: -14...14), y: point.y - 34)
            label.alpha = 0
        }, completion: { _ in label.removeFromSuperview() })
    }

    /// Mỗi nhân vật một kiểu: emoji bắn ra, độ dày và nét đứt của "tay".
    private static func style(_ m: TypingMascot) -> (emoji: String, width: CGFloat, dash: [NSNumber]?) {
        switch m {
        case .drop: return ("💧", 4, nil)
        case .frog: return ("🍀", 7, nil)
        case .octopus: return ("🫧", 9, [1, 11])
        case .cloud: return ("❄️", 3, [2, 7])
        case .bee: return ("🌼", 3, [6, 6])
        case .ghost: return ("👻", 12, nil)
        case .gif: return ("✨", 3, nil)
        case .off, .buddy:
            let own = ["dragon": "🔥", "chick": "⭐️", "boy": "🎵", "cat": "🐾", "girl": "💕", "panda": "🎋", "shiba": "🦴", "pig": "🌾"]
            let raw = defaults?.string(forKey: BuddyCharacter.key) ?? BuddyCharacter.defaultValue.rawValue
            return (own[raw] ?? "✨", 5, nil)
        }
    }

    static func install(in host: UIView) {
        let m = TypingMascot.current(defaults)
        let old = host.viewWithTag(tag) as? UIImageView
        guard m != .off, m != .buddy else { old?.removeFromSuperview(); return }
        let v = old ?? UIImageView()
        let choice = defaults?.string(forKey: TypingMascot.key) ?? m.rawValue
        if v.accessibilityIdentifier != choice {
            v.accessibilityIdentifier = choice
            v.contentMode = .scaleAspectFit
            if m == .gif { v.image = GifBuddy.image(String(choice.dropFirst(4))) }
            else { v.image = lively ? m.blinking() : m.image() }
        }
        if lively, v.layer.animation(forKey: "idle") == nil {
            let bob = CABasicAnimation(keyPath: "transform.translation.y")   // lơ lửng nhẹ
            bob.fromValue = -1.5
            bob.toValue = 2.5
            bob.duration = 1.1
            bob.autoreverses = true
            bob.repeatCount = .infinity
            v.layer.add(bob, forKey: "idle")
        }
        v.tag = tag
        v.frame = CGRect(x: host.bounds.width - 40, y: 2, width: 38, height: 38)
        v.autoresizingMask = .flexibleLeftMargin
        v.layer.zPosition = 1001
        if v.superview == nil { host.addSubview(v) }
    }

    static func tap(_ key: UIView) {
        let m = TypingMascot.current(defaults)
        guard m != .off, !UIAccessibility.isReduceMotionEnabled,
              let host = sequence(first: key, next: \.superview).first(where: { $0 is KeyboardView }) as? KeyboardView
        else { return }
        install(in: host)
        let start: CGPoint
        if let v = host.viewWithTag(tag) {
            start = v.center
            react(v)
        } else if let b = host.buddy, !b.isHidden {
            start = b.center
        } else { return }

        let end = key.convert(CGPoint(x: key.bounds.midX, y: key.bounds.midY), to: host)
        let look = style(m)
        if lively { sparkle(look.emoji, at: end, in: host) }
        let path = UIBezierPath()
        path.move(to: start)
        path.addQuadCurve(to: end, controlPoint: CGPoint(x: (start.x + end.x) / 2 + 24, y: min(start.y, end.y) - 10))

        let arm = CAShapeLayer()
        arm.path = path.cgPath
        arm.fillColor = nil
        arm.strokeColor = m.color.cgColor
        arm.lineWidth = look.width
        arm.lineDashPattern = look.dash
        arm.opacity = m == .ghost ? 0.5 : 1
        arm.lineCap = .round
        arm.zPosition = 900
        let reach = CAKeyframeAnimation(keyPath: "strokeEnd")
        reach.values = [0, 1, 1, 0]
        reach.keyTimes = [0, 0.35, 0.65, 1]
        add(arm, reach, 0.28, to: host)

        // gợn tròn đọng lại trên phím
        let ring = CAShapeLayer()
        ring.bounds = CGRect(x: 0, y: 0, width: 22, height: 11)
        ring.position = CGPoint(x: end.x, y: end.y + 10)
        ring.path = UIBezierPath(ovalIn: ring.bounds).cgPath
        ring.fillColor = m.color.withAlphaComponent(0.2).cgColor
        ring.strokeColor = m.color.cgColor
        ring.lineWidth = 1.5
        ring.zPosition = 899
        ring.opacity = 0
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        add(ring, fade, 1.6, to: host)
    }

    private static func add(_ layer: CALayer, _ a: CAAnimation, _ time: Double, to host: UIView) {
        a.duration = time
        CATransaction.begin()
        CATransaction.setCompletionBlock { layer.removeFromSuperlayer() }
        host.layer.addSublayer(layer)
        layer.add(a, forKey: "fx")
        CATransaction.commit()
    }
}
