# Milo branding

The app is named **Milo**, after Milo of Croton, the wrestler who carried a calf every day until
it grew into a bull: the original progressive-overload story.

## Logo

The logo is a geometric black figure of Milo carrying the bull, on the app's turquoise (#1DD3E3).
It was traced from the source artwork into vector polygons so it stays sharp at any size:

- `milo_figure.json`: the traced figure (15 polygons, coordinates in a box 1000 units tall).
- `trace-figure.py`: how it was traced (OpenCV threshold, contours, polygon simplification).
- `render-figure.swift`: renders the figure to PNG on a Mac.

```bash
swiftc -O render-figure.swift -o render-figure
./render-figure milo_figure.json 1024 0.72 1DD3E3 AppIcon.png        # app icon
./render-figure milo_figure.json 200 0.9 clear LaunchLogo.png        # launch screen, 1x
./render-figure milo_figure.json 400 0.9 clear LaunchLogo@2x.png
./render-figure milo_figure.json 600 0.9 clear LaunchLogo@3x.png
```

Arguments: figure file, canvas size in px, figure height as a fraction of the canvas, background
(hex colour, or `clear` for transparent), output path.

## Xcode setup

In `Assets.xcassets`:
- `AppIcon.appiconset`: single 1024×1024 universal iOS icon (`AppIcon.png`), opaque.
- `LaunchLogo.imageset`: the three transparent launch PNGs at 1x/2x/3x.
- `LaunchBackground.colorset`: sRGB #1DD3E3 (red 0.114, green 0.827, blue 0.890).

Target build settings:
- `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`
- `INFOPLIST_KEY_CFBundleDisplayName = Milo`
- `INFOPLIST_FILE = Info.plist` (this folder's `Info.plist`, placed next to the `.xcodeproj`,
  outside the synced source folder). It adds the `UILaunchScreen` entry and the bundled fonts, and
  is merged with Xcode's generated Info.plist.
- Remove `INFOPLIST_KEY_UILaunchScreen_Generation`, which would otherwise generate an empty
  launch screen.

## Gotcha: stale launch screen in the Simulator

iOS caches launch screens. After changing the launch image or colour, a reinstall alone may still
show the old one. Restart the Simulator (or delete and reinstall the app on a device) to see the
new launch screen.
