# Milo branding

The app is named **Milo**, after Milo of Croton, the wrestler who carried a calf
every day until it grew into a bull: the original progressive-overload story.

## Logo

"Milo" in **Bodoni 72 Book Italic** (PostScript name `BodoniSvtyTwoITCTT-BookIta`,
ships with macOS), black on white, opaque (no alpha).

Images are generated with `render-logo.swift` on a Mac:

```bash
swiftc -O render-logo.swift -o render
./render BodoniSvtyTwoITCTT-BookIta 1024 0.64 AppIcon.png
./render BodoniSvtyTwoITCTT-BookIta 200 0.8 LaunchLogo.png
./render BodoniSvtyTwoITCTT-BookIta 400 0.8 LaunchLogo@2x.png
./render BodoniSvtyTwoITCTT-BookIta 600 0.8 LaunchLogo@3x.png
```

Arguments: font PostScript name, canvas size in px, width of the word as a
fraction of the canvas, output path.

## Xcode setup

In `Assets.xcassets`:
- `AppIcon.appiconset`: single 1024×1024 universal iOS icon (`AppIcon.png`).
- `LaunchLogo.imageset`: the three launch logo PNGs at 1x/2x/3x.
- `LaunchBackground.colorset`: plain white (no dark variant, so the launch
  screen stays white in dark mode).

Target build settings:
- `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`
- `INFOPLIST_KEY_CFBundleDisplayName = Milo`
- `INFOPLIST_FILE = Info.plist` (this folder's `Info.plist`, placed next to the
  `.xcodeproj`, outside the synced source folder). It adds the `UILaunchScreen`
  entry and is merged with Xcode's generated Info.plist.
- Remove `INFOPLIST_KEY_UILaunchScreen_Generation`, which would otherwise generate
  an empty launch screen.
