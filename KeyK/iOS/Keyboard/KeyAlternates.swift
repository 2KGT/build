import CoreGraphics
import Foundation

enum KeyAlternates {
    static let digits: [Character: String] = [
        "q": "1", "w": "2", "e": "3", "r": "4", "t": "5",
        "y": "6", "u": "7", "i": "8", "o": "9", "p": "0",
    ]
    static let symbols: [Character: String] = [
        "a": "@", "s": "#", "d": "$", "f": "_", "g": "&", "h": "-", "j": "+", "k": "(", "l": ")",
        "z": "*", "x": "\"", "c": "%", "v": ":", "b": "/", "n": "!", "m": "?",
    ]

    static let padHints: [Character: String] = [
        "q": "1", "w": "2", "e": "3", "r": "4", "t": "5",
        "y": "6", "u": "7", "i": "8", "o": "9", "p": "0",
        "a": "@", "s": "#", "d": "$", "f": "&", "g": "*",
        "h": "(", "j": ")", "k": "'", "l": "\"",
        "z": "%", "x": "-", "c": "+", "v": "=", "b": "/", "n": ";", "m": ":",
    ]
    static func padMap() -> [Character: String] { padHints }

    static let holdDelay: TimeInterval = 0.38
    static let slop: CGFloat = 10

    static func flickDownEnabled(setting: Bool, swipeTyping: Bool, isPad: Bool,
                                 alternates: [Character: String]) -> Bool {
        setting && !swipeTyping && !isPad && !alternates.isEmpty
    }
    static func flickUpEnabled(setting: Bool, isPad: Bool, alternates: [Character: String]) -> Bool {
        setting && !isPad && !alternates.isEmpty
    }
    static func isTopRow(keyMinY: CGFloat, keyHeight: CGFloat, keyAreaTop: CGFloat) -> Bool {
        keyHeight > 0 && keyMinY - keyAreaTop < keyHeight / 2
    }
    static let flickDownDistance: CGFloat = 24
    static func isFlickDown(dx: CGFloat, dy: CGFloat) -> Bool {
        dy >= flickDownDistance && dy >= 2 * abs(dx)
    }
    static func flickPreview(enabled: Bool, alt: String?, dx: CGFloat, dy: CGFloat) -> String? {
        enabled && isFlickDown(dx: dx, dy: dy) ? alt : nil
    }

    static func map(numbers: Bool, symbols sym: Bool, numberRow: Bool,
                    isPad: Bool = false, accessibility: Bool = false) -> [Character: String] {
        guard !isPad, !accessibility else { return [:] }
        var m: [Character: String] = [:]
        if numbers, !numberRow { m.merge(digits) { a, _ in a } }
        if sym { m.merge(symbols) { a, _ in a } }
        return m
    }

    static func shiftMap(enabled: Bool, numbers: Bool, symbols sym: Bool, numberRow: Bool,
                         isPad: Bool = false, accessibility: Bool = false) -> [Character: String] {
        guard enabled else { return [:] }
        return map(numbers: numbers || numberRow, symbols: sym, numberRow: false,
                   isPad: isPad, accessibility: accessibility)
    }

    static func punctFlick(_ key: String, setting: Bool, alternates: [Character: String]) -> String? {
        guard setting, !alternates.isEmpty else { return nil }
        switch key { case ",": return "."; case ".": return ","; default: return nil }
    }
    static let punctFlickDistance: CGFloat = 16
    static func isPunctFlick(dx: CGFloat, dy: CGFloat) -> Bool {
        dy >= punctFlickDistance && dy >= 2 * abs(dx)
    }

    static let commaAlt = "."
    static func commaHold(alternates: [Character: String]) -> Bool { !alternates.isEmpty }
    static func holdComma(_ commits: KeyCommitQueue, id: ObjectIdentifier, alt: String = commaAlt,
                          fire: @escaping (String) -> Void) -> Bool {
        guard commits.isArmed(id) else { return false }
        commits.disarm(id)
        commits.arm(id) { fire(alt) }
        return true
    }

    static func numbersSettingVisible(numberRow: Bool) -> Bool { !numberRow }

    struct Hold: Equatable {
        let alt: String
        let start: CGPoint
        private(set) var fired = false
        private(set) var cancelled = false

        init(alt: String, start: CGPoint) { self.alt = alt; self.start = start }

        mutating func move(to p: CGPoint) -> Bool {
            guard !fired, !cancelled else { return false }
            if hypot(p.x - start.x, p.y - start.y) > KeyAlternates.slop { cancelled = true; return true }
            return false
        }
        mutating func cancel() { if !fired { cancelled = true } }
        mutating func fire() -> Bool {
            guard !fired, !cancelled else { return false }
            fired = true
            return true
        }
        var commit: String? { fired ? alt : nil }
    }
}

struct ShiftHold {
    typealias Shift = SuggestionCase.Shift
    static let doubleTap: TimeInterval = 0.3
    static let rollover: TimeInterval = 0.15

    private(set) var held = false
    private var before: Shift = .off
    private var pressed: Shift = .off
    private var lastTap: TimeInterval?
    private var downAt: TimeInterval = 0
    private var symbolsUsed = false
    private var lettersUsed = false

    var holdsCapital: Bool { held && lettersUsed }

    mutating func down(_ cur: Shift, now: TimeInterval) -> Shift {
        before = cur
        held = true; symbolsUsed = false; lettersUsed = false
        let next: Shift
        if let t = lastTap, now - t < Self.doubleTap { next = .capsLock; lastTap = nil }
        else { next = cur == .off ? .once : .off; lastTap = now }
        downAt = now
        pressed = next
        return next
    }

    mutating func symbol(_ label: Character, map: [Character: String], now: TimeInterval) -> String? {
        guard held, now - downAt >= Self.rollover, let s = map[label] else { return nil }
        symbolsUsed = true
        return s
    }

    mutating func letter(_ cur: Shift, now: TimeInterval) -> Shift {
        guard held, now - downAt >= Self.rollover else { return cur }
        lettersUsed = true
        return cur == .off ? .once : cur
    }

    mutating func up(_ cur: Shift) -> Shift {
        guard held else { return cur }
        held = false
        guard symbolsUsed || lettersUsed else { return cur }
        symbolsUsed = false; lettersUsed = false
        lastTap = nil
        return (before == .capsLock || pressed == .capsLock) ? .capsLock : .off
    }

    mutating func cancel() { held = false; symbolsUsed = false; lettersUsed = false }
}
