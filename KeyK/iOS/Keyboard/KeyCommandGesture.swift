import CoreGraphics
import Foundation

enum KeyCommand: String, CaseIterable, Equatable {
    case copy, cut, paste

    static func forKey(_ base: Character) -> KeyCommand? {
        switch base {
        case "c", "C": return .copy
        case "x", "X": return .cut
        case "v", "V": return .paste
        default: return nil
        }
    }

    var viLabel: String {
        switch self {
        case .copy: return LK("Sao chép")
        case .cut: return LK("Cắt")
        case .paste: return LK("Dán")
        }
    }
}

struct KeyCommandGesture: Equatable {
    enum State: Equatable { case tracking, armed, rejected }
    enum Event: Equatable { case none, armed, disarmed, rejected }

    struct Params: Equatable {
        var lateralKeys: CGFloat = 0.5
        var slope: CGFloat = 0.45
        var downKeys: CGFloat = 0.5
        var armMargin: CGFloat = 4
    }

    let command: KeyCommand?
    let start: CGPoint
    let keyAreaTop: CGFloat
    let pitch: CGFloat
    let params: Params
    private(set) var state: State = .tracking

    static func begin(enabled: Bool, key: Character, start: CGPoint, keyAreaTop: CGFloat,
                      keyPitch: CGFloat, params: Params = Params()) -> KeyCommandGesture? {
        guard enabled, keyPitch > 0, let cmd = KeyCommand.forKey(key) else { return nil }
        return KeyCommandGesture(command: cmd, start: start, keyAreaTop: keyAreaTop,
                                 pitch: keyPitch, params: params)
    }

    static func beginUp(start: CGPoint, keyAreaTop: CGFloat, keyPitch: CGFloat,
                        params: Params = Params()) -> KeyCommandGesture? {
        guard keyPitch > 0 else { return nil }
        return KeyCommandGesture(command: nil, start: start, keyAreaTop: keyAreaTop,
                                 pitch: keyPitch, params: params)
    }

    var isArmed: Bool { state == .armed }
    var isCandidate: Bool { state != .rejected }

    func isVertical(_ p: CGPoint) -> Bool {
        let dy = start.y - p.y
        let dx = abs(p.x - start.x)
        if dy < -params.downKeys * pitch { return false }
        return dx <= params.lateralKeys * pitch + params.slope * max(dy, 0)
    }

    @discardableResult
    mutating func move(to p: CGPoint) -> Event {
        guard state != .rejected else { return .none }
        guard isVertical(p) else { state = .rejected; return .rejected }
        switch state {
        case .tracking where p.y <= keyAreaTop - params.armMargin:
            state = .armed
            return .armed
        case .armed where p.y > keyAreaTop:
            state = .tracking
            return .disarmed
        default:
            return .none
        }
    }

    @discardableResult
    mutating func reject() -> Event {
        guard state != .rejected else { return .none }
        state = .rejected
        return .rejected
    }

    mutating func end(at p: CGPoint) -> KeyCommand? {
        endArmed(at: p) ? command : nil
    }

    mutating func endArmed(at p: CGPoint) -> Bool {
        move(to: p)
        let armed = state == .armed
        state = .rejected
        return armed
    }
}

protocol KeyCommandHost: AnyObject {
    var selectedText: String? { get }
    func insertText(_ text: String)
    func deleteBackward()
}

protocol KeyCommandClipboard: AnyObject {
    var string: String? { get set }
}

enum KeyCommandRunner {
    enum Outcome: Equatable {
        case copied(String)
        case cut(String)
        case pasted(String)
        case nothingSelected
        case clipboardEmpty
        case needsFullAccess
    }

    static func precheck(_ cmd: KeyCommand, selectedText: String?, fullAccess: Bool) -> Outcome? {
        guard fullAccess else { return .needsFullAccess }
        switch cmd {
        case .copy, .cut: return (selectedText?.isEmpty ?? true) ? .nothingSelected : nil
        case .paste: return nil
        }
    }

    static func run(_ cmd: KeyCommand, host: KeyCommandHost, clipboard: KeyCommandClipboard,
                    fullAccess: Bool, paste: () -> String?) -> Outcome {
        let sel = cmd == .paste ? nil : host.selectedText
        if let blocked = precheck(cmd, selectedText: sel, fullAccess: fullAccess) { return blocked }
        switch cmd {
        case .copy, .cut:
            let s = sel ?? ""
            clipboard.string = s
            if cmd == .copy { return .copied(s) }
            host.deleteBackward()
            return .cut(s)
        case .paste:
            guard let s = paste(), !s.isEmpty else { return .clipboardEmpty }
            return .pasted(s)
        }
    }

    static func hint(_ o: Outcome) -> String? {
        switch o {
        case .nothingSelected: return LK("Chưa chọn chữ")
        case .clipboardEmpty: return LK("Clipboard trống")
        case .needsFullAccess: return LK("Cần Truy cập đầy đủ")
        case .copied, .cut, .pasted: return nil
        }
    }

    static func logKind(_ o: Outcome) -> String {
        switch o {
        case .copied: return "copied"
        case .cut: return "cut"
        case .pasted: return "pasted"
        case .nothingSelected: return "nothingSelected"
        case .clipboardEmpty: return "clipboardEmpty"
        case .needsFullAccess: return "needsFullAccess"
        }
    }
}

enum KeyCommandPolicy {
    static func enabled(setting: Bool, traits: FieldTraits?, voiceOver: Bool) -> Bool {
        guard setting, !voiceOver else { return false }
        return traits?.secure != true
    }
}
