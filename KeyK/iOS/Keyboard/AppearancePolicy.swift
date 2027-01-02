import UIKit

enum AppearancePolicy {
    static func isDark(appearance: UIKeyboardAppearance, style: UIUserInterfaceStyle) -> Bool {
        _ = appearance
        return style == .dark
    }

    static func presentationDark(fieldAppearance: UIKeyboardAppearance?, viewStyle: UIUserInterfaceStyle,
                                 controllerStyle: UIUserInterfaceStyle) -> Bool {
        let style = viewStyle == .unspecified ? controllerStyle : viewStyle
        return isDark(appearance: fieldAppearance ?? .default, style: style)
    }
}
