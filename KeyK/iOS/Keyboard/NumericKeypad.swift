import UIKit

enum NumericKeypad {
    enum Style: Equatable {
        case digits
        case decimal(separator: String)
        case phone
    }

    enum CornerKey: Equatable {
        case globe          // chỉ khi host cần phím đổi bàn phím (máy có nút Home)
        case letters        // "ABC" → bàn chữ đầy đủ
        case text(String)   // dấu thập phân / * / #
        case paste          // 📋 dán số vừa copy (chỉ khi có Toàn quyền — bàn phím không có thì không đọc được clipboard)
    }

    static func style(keyboardType: UIKeyboardType, contentType: UITextContentType?,
                      isPad: Bool, decimalSeparator: String? = Locale.current.decimalSeparator) -> Style? {
        guard !isPad else { return nil }
        switch keyboardType {
        case .numberPad, .asciiCapableNumberPad: return .digits
        case .decimalPad: return .decimal(separator: separator(decimalSeparator))
        case .phonePad: return .phone
        case .default, .asciiCapable:
            return contentType == .oneTimeCode ? .digits : nil
        default: return nil
        }
    }

    static func separator(_ s: String?) -> String {
        s == "," ? "," : "."
    }

    static let holdOpenSeconds: CFTimeInterval = 0.5
    static func holdOpens(elapsed: CFTimeInterval, slidOverKey: Bool, fieldHasKeypad: Bool) -> Bool {
        !fieldHasKeypad && !slidOverKey && elapsed >= holdOpenSeconds
    }
    static func heldStyle(decimalSeparator: String? = Locale.current.decimalSeparator) -> Style {
        .decimal(separator: separator(decimalSeparator))
    }

    static let gridRows: [[String]] = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

    static func letters(under digit: String, style: Style) -> String {
        switch digit {
        case "2": return "ABC"
        case "3": return "DEF"
        case "4": return "GHI"
        case "5": return "JKL"
        case "6": return "MNO"
        case "7": return "PQRS"
        case "8": return "TUV"
        case "9": return "WXYZ"
        case "0": return style == .phone ? "+" : ""
        default: return ""
        }
    }

    static func corner(style: Style, needsGlobe: Bool, paste: Bool = false) -> [CornerKey] {
        var out: [CornerKey] = needsGlobe ? [.globe] : []
        out.append(.letters)
        switch style {
        case .digits: break
        case .decimal(let sep): out.append(.text(sep))
        case .phone: out += [.text("*"), .text("#")]
        }
        if paste { out.append(.paste) }
        return out
    }

    static func cleanPaste(_ text: String?, style: Style) -> String {
        guard let text, !text.isEmpty else { return "" }
        var out = ""
        var hasDigit = false
        for u in text.unicodeScalars {
            if u.properties.numericType == .decimal, let v = u.properties.numericValue, v >= 0, v <= 9 {
                out.append(String(Int(v))); hasDigit = true
                continue
            }
            switch style {
            case .phone:
                if u == "*" || u == "#" { out.unicodeScalars.append(u) }
                else if (u == "+" || u == "\u{FF0B}") && out.isEmpty { out.append("+") }
            case .decimal:
                if u == "." || u == "," { out.unicodeScalars.append(u) }
            case .digits: break
            }
        }
        return hasDigit ? out : ""
    }

    static func holdChoices(for key: String, style: Style) -> [String] {
        switch (key, style) {
        case ("0", .phone): return ["+"]
        case (",", .decimal): return ["."]
        case (".", .decimal): return [","]
        default: return []
        }
    }

    static let maxWidth: CGFloat = 560

    static func sideMargin(keysWidth: CGFloat, margin: CGFloat) -> CGFloat {
        max(margin, (keysWidth - maxWidth) / 2)
    }

    static func cellWidth(keysWidth: CGFloat, margin: CGFloat, gap: CGFloat) -> CGFloat {
        let m = sideMargin(keysWidth: keysWidth, margin: margin)
        return max((keysWidth - 2 * m - 2 * gap) / 3, 0)
    }

    static func typography(landscape: Bool) -> (digit: CGFloat, letters: CGFloat) {
        landscape ? (22, 0) : (26, 10)
    }

}

extension FieldTraits {
    func keypadStyle(isPad: Bool, decimalSeparator: String? = Locale.current.decimalSeparator)
        -> NumericKeypad.Style? {
        NumericKeypad.style(keyboardType: keyboardType, contentType: contentType,
                            isPad: isPad, decimalSeparator: decimalSeparator)
    }
}
