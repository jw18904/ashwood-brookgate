import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The app's typeface: Instrument Serif (SIL Open Font License, bundled in Fonts/).
/// It has a single weight (Regular, plus Italic), so hierarchy comes from size, not boldness.
/// It's a condensed display face, so sizes run a little larger than the iOS defaults.
enum AppFont {
    static let postScriptName = "InstrumentSerif-Regular"
    static let italicPostScriptName = "InstrumentSerif-Italic"

    /// Point size for each text style at the default Dynamic Type setting.
    static func size(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 40
        case .title: return 32
        case .title2: return 27
        case .title3: return 23
        case .headline: return 21
        case .body: return 19
        case .callout: return 18
        case .subheadline: return 17
        case .footnote: return 15
        case .caption: return 14
        case .caption2: return 13
        default: return 19
        }
    }

    #if canImport(UIKit)
    /// A UIKit font at `size`, scaled for Dynamic Type.
    static func uiFont(size: CGFloat, textStyle: UIFont.TextStyle) -> UIFont {
        let font = UIFont(name: postScriptName, size: size) ?? .systemFont(ofSize: size)
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: font)
    }

    /// Applies the typeface to UIKit-drawn text SwiftUI can't style directly:
    /// navigation bar titles, tab bar labels and segmented controls.
    static func applyToSystemBars() {
        let nav = UINavigationBar.appearance()
        nav.largeTitleTextAttributes = [.font: uiFont(size: 40, textStyle: .largeTitle)]
        nav.titleTextAttributes = [.font: uiFont(size: 21, textStyle: .headline)]

        let tabFont = uiFont(size: 12, textStyle: .caption2)
        let tabItem = UITabBarItem.appearance()
        tabItem.setTitleTextAttributes([.font: tabFont], for: .normal)
        tabItem.setTitleTextAttributes([.font: tabFont], for: .selected)

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithDefaultBackground()
        for layout in [tabAppearance.stackedLayoutAppearance,
                       tabAppearance.inlineLayoutAppearance,
                       tabAppearance.compactInlineLayoutAppearance] {
            layout.normal.titleTextAttributes = [.font: tabFont]
            layout.selected.titleTextAttributes = [.font: tabFont]
        }
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance

        let segmentedFont = uiFont(size: 15, textStyle: .footnote)
        let segmented = UISegmentedControl.appearance()
        segmented.setTitleTextAttributes([.font: segmentedFont], for: .normal)
        segmented.setTitleTextAttributes([.font: segmentedFont], for: .selected)
    }
    #endif
}

extension Font {
    /// Instrument Serif at the size of `style`, scaling with Dynamic Type.
    static func appFont(_ style: Font.TextStyle) -> Font {
        .custom(AppFont.postScriptName, size: AppFont.size(for: style), relativeTo: style)
    }

    /// Instrument Serif Italic, for emphasis (the font has no bold).
    static func appFontItalic(_ style: Font.TextStyle) -> Font {
        .custom(AppFont.italicPostScriptName, size: AppFont.size(for: style), relativeTo: style)
    }
}
