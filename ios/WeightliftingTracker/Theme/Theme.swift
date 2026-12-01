import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The app's colours.
enum Theme {
    /// Orange #EE8F46, behind every screen.
    static let background = Color(red: 238 / 255, green: 143 / 255, blue: 70 / 255)
    /// Slightly darker panels for list rows and cards.
    static let panel = Color.black.opacity(0.10)
    /// Jost (main text and headings).
    static let mainText = Color.white
    /// Instrument Serif (small text).
    static let smallText = Color.black
    /// Records and PRs: gold, always shown on black (gold on the orange would be hard to read).
    static let gold = Color(red: 0.96, green: 0.78, blue: 0.26)
    static let goldGradient = LinearGradient(colors: [Color(red: 1.0, green: 0.88, blue: 0.54),
                                                      Color(red: 0.88, green: 0.66, blue: 0.0)],
                                             startPoint: .top, endPoint: .bottom)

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

    /// Orange background for a List or Form.
    func themedList() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.background)
            // No blurred fade under the top bar as the list scrolls: it stays plain Milo orange.
            .scrollEdgeEffectHidden(true, for: .top)
    }
}
