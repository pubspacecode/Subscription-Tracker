# Renewlia identity

A glowing renewal loop around the Renewlia “R” mark, with an empty counter on a deep-purple field. `app-icon.png` and `logo-foreground.png` are the approved artwork masters. Run `python3 scripts/generate_icons.py` on macOS to resize these masters into platform assets; the script does not redraw the mark.

- `app-icon.png`: 1024×1024, opaque sRGB, square corners. Bundled for the Flutter splash/onboarding, and used to generate the iPhone/iPad icon size slots.
- `app-icon-dark.png`: dark appearance with lavender ink; `app-icon-tinted.png`: grayscale appearance for system tinting. Both are registered in the iOS icon catalog.
- `google-play-icon.png`: 512×512, 32-bit RGBA sRGB PNG, opaque artwork, below 1 MB. This is the Play Console listing upload; Android launcher assets are separate.
- `logo.svg`: SVG wrapper for the approved app icon. `logo-foreground.png`: transparent symbol for adaptive launcher icons and other brand uses.
- `logo-badge.png`: rounded, transparent-corner presentation for the native iOS launch screen. Rounded presentation images are not used as store icon uploads.
- `logo-preview.png`: compact presentation preview.

Android uses a dark background and a transparent foreground raster in `mipmap-anydpi-v26`; the mark is padded for the adaptive icon safe area. `mipmap-anydpi-v33` reuses the foreground alpha for themed icons. Density-specific PNG fallbacks are also generated.

iOS keeps opaque square store/master artwork; the system applies its own app-icon mask. Xcode's asset compiler validates the default/dark/tinted catalog. The static native launch logo and Flutter launch/onboarding branding use the same mark. No new package or network dependency was added.

References checked 18 October 2026:

- [Apple app icon guidance](https://developer.apple.com/design/human-interface-guidelines/app-icons)
- [Apple asset catalog configuration](https://developer.apple.com/documentation/xcode/configuring-your-app-icon)
- [Android adaptive icons and safe area](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive)
- [Google Play listing icon specifications](https://developer.android.com/distribute/google-play/resources/icon-design-specifications)

The current asset-catalog implementation supports the existing iOS 16 minimum.
