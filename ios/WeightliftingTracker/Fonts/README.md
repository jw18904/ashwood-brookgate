# Fonts

The app uses two typefaces, both under the SIL Open Font License (licences in this folder):

- **Jost ExtraBold Italic** (`Jost-ExtraBoldItalic.ttf`): titles, headings, buttons and body text.
- **Instrument Serif Italic** (`InstrumentSerif-Italic.ttf`): smaller text such as captions and footnotes.

`Jost-ExtraBoldItalic.ttf` is the static instance from the Google Fonts download of Jost
(fonts.google.com/specimen/Jost → Download family → `static/Jost-ExtraBoldItalic.ttf`). It isn't
committed here; the Xcode project on the Mac has the copy that ships in the app, and the original
download is archived in the project's `Design/Font downloads` folder.

Both files must be listed under `UIAppFonts` in `Branding/Info.plist`. Which font each text style
uses is set in `Theme/AppFont.swift`.
