import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The app's two typefaces (both SIL Open Font License, bundled in Fonts/):
/// - Jost ExtraBold Italic for titles, headings, buttons and body text.
/// - Instrument Serif Italic for smaller text: captions, details and footnotes.
enum AppFont {
    static let main = "Jost-ExtraBoldItalic"
    static let small = "InstrumentSerif-Italic"

    /// Which typeface a text style uses.
    static func name(for style: Font.TextStyle) -> String {
        switch style {
        case .subheadline, .footnote, .caption, .caption2: return small
        default: return main
        }
    }

    /// Point size for each text style at the default Dynamic Type setting.
    /// Instrument Serif is condensed, so the small styles run a little larger than iOS defaults.
    static func size(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 17
        case .footnote: return 15
        case .caption: return 14
        case .caption2: return 13
        default: return 17
        }
    }

    #if canImport(UIKit)
    /// A UIKit font scaled for Dynamic Type.
    static func uiFont(_ name: String, size: CGFloat, textStyle: UIFont.TextStyle) -> UIFont {
        let font = UIFont(name: name, size: size) ?? .systemFont(ofSize: size)
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: font)
    }

    /// Applies the typefaces to UIKit-drawn text SwiftUI can't style directly:
    /// navigation bar titles, tab bar labels and segmented controls.
    static func applyToSystemBars() {
        let nav = UINavigationBar.appearance()
        nav.largeTitleTextAttributes = [.font: uiFont(main, size: 34, textStyle: .largeTitle), .foregroundColor: Theme.uiMainText]
        nav.titleTextAttributes = [.font: uiFont(main, size: 17, textStyle: .headline), .foregroundColor: Theme.uiMainText]

        // The bar stays Milo orange when the page scrolls under it, rather than a tinted blur
        // of whatever is behind it.
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = UIColor(Theme.background)
        bar.shadowColor = .clear
        bar.largeTitleTextAttributes = nav.largeTitleTextAttributes ?? [:]
        bar.titleTextAttributes = nav.titleTextAttributes ?? [:]
        nav.standardAppearance = bar
        nav.scrollEdgeAppearance = bar
        nav.compactAppearance = bar
        nav.compactScrollEdgeAppearance = bar

        // Search boxes type (and show their prompt) in the serif.
        UITextField.appearance(whenContainedInInstancesOf: [UISearchBar.self]).font =
            uiFont(small, size: 19, textStyle: .body)

        let tabFont = uiFont(small, size: 13, textStyle: .caption2)
        let tabItem = UITabBarItem.appearance()
        let tabAttributes: [NSAttributedString.Key: Any] = [.font: tabFont, .foregroundColor: Theme.uiSmallText]
        tabItem.setTitleTextAttributes(tabAttributes, for: .normal)
        tabItem.setTitleTextAttributes(tabAttributes, for: .selected)

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithDefaultBackground()
        for layout in [tabAppearance.stackedLayoutAppearance,
                       tabAppearance.inlineLayoutAppearance,
                       tabAppearance.compactInlineLayoutAppearance] {
            layout.normal.titleTextAttributes = tabAttributes
            layout.selected.titleTextAttributes = tabAttributes
        }
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance

        let segmentedFont = uiFont(small, size: 15, textStyle: .footnote)
        let segmented = UISegmentedControl.appearance()
        let segmentedAttributes: [NSAttributedString.Key: Any] = [.font: segmentedFont, .foregroundColor: Theme.uiSmallText]
        segmented.setTitleTextAttributes(segmentedAttributes, for: .normal)
        segmented.setTitleTextAttributes(segmentedAttributes, for: .selected)
    }
    #endif
}

extension Font {
    /// The app font for `style`: Jost ExtraBold Italic for main text and headings,
    /// Instrument Serif Italic for small text. Scales with Dynamic Type.
    static func appFont(_ style: Font.TextStyle) -> Font {
        .custom(AppFont.name(for: style), size: AppFont.size(for: style), relativeTo: style)
    }
}
