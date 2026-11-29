import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The app's typeface: Libre Caslon Text (SIL Open Font License, bundled in Fonts/),
/// a free Caslon revival chosen to match the Big Caslon logo.
enum AppFont {
    static let postScriptName = "LibreCaslonText-Regular"

    /// Default point size for each text style (Dynamic Type "Large").
    static func size(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline, .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        default: return 17
        }
    }

    #if canImport(UIKit)
    /// A UIKit font at a given weight (400 regular … 700 bold), scaled for Dynamic Type.
    static func uiFont(size: CGFloat, weight: CGFloat, textStyle: UIFont.TextStyle) -> UIFont {
        let wghtAxis = 0x7767_6874 // 'wght'
        let descriptor = UIFontDescriptor(name: postScriptName, size: size).addingAttributes([
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wghtAxis: weight]
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: font)
    }

    /// Applies the typeface to UIKit-drawn text SwiftUI can't style directly:
    /// navigation bar titles, tab bar labels and segmented controls.
    static func applyToSystemBars() {
        let nav = UINavigationBar.appearance()
        nav.largeTitleTextAttributes = [.font: uiFont(size: 34, weight: 700, textStyle: .largeTitle)]
        nav.titleTextAttributes = [.font: uiFont(size: 17, weight: 600, textStyle: .headline)]

        let tabFont = uiFont(size: 10, weight: 500, textStyle: .caption2)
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

        let segmented = UISegmentedControl.appearance()
        segmented.setTitleTextAttributes([.font: uiFont(size: 13, weight: 400, textStyle: .footnote)], for: .normal)
        segmented.setTitleTextAttributes([.font: uiFont(size: 13, weight: 600, textStyle: .footnote)], for: .selected)
    }
    #endif
}

extension Font {
    /// Libre Caslon Text at the size of `style`, scaling with Dynamic Type.
    static func caslon(_ style: Font.TextStyle) -> Font {
        let font = Font.custom(AppFont.postScriptName, size: AppFont.size(for: style), relativeTo: style)
        return style == .headline ? font.weight(.semibold) : font
    }
}
