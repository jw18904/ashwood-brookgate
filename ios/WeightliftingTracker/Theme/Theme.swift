import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The app's colours.
enum Theme {
    /// Turquoise #1DD3E3, behind every screen.
    static let background = Color(red: 29 / 255, green: 211 / 255, blue: 227 / 255)
    /// Slightly darker panels for list rows and cards.
    static let panel = Color.black.opacity(0.10)
    /// Jost (main text and headings).
    static let mainText = Color.white
    /// Instrument Serif (small text).
    static let smallText = Color.black

    #if canImport(UIKit)
    static let uiMainText = UIColor.white
    static let uiSmallText = UIColor.black
    #endif
}

extension AppFont {
    /// Text colour that goes with each style's typeface.
    static func color(for style: Font.TextStyle) -> Color {
        name(for: style) == small ? Theme.smallText : Theme.mainText
    }
}

extension View {
    /// The app font for `style`, in its matching colour
    /// (white Jost for main text, black Instrument Serif for small text).
    func appFont(_ style: Font.TextStyle) -> some View {
        font(.appFont(style)).foregroundStyle(AppFont.color(for: style))
    }

    /// Turquoise background for a List or Form.
    func themedList() -> some View {
        scrollContentBackground(.hidden).background(Theme.background)
    }
}
