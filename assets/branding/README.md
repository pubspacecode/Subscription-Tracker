# Subscription Tracker identity

A custom calendar and renewal-loop mark, with white strokes over the app's lavender gradient. One set of vector paths in `logo.json` generates every platform variant. Run `python3 scripts/generate_icons.py` on macOS to regenerate them; Swift/AppKit and `sips` are the only rendering tools used.

- `app-icon.png`: 1024×1024, opaque sRGB, square corners. Bundled for the Flutter splash/onboarding, and used to generate the iPhone/iPad icon size slots.
- `app-icon-dark.png`: dark appearance with lavender ink; `app-icon-tinted.png`: grayscale appearance for system tinting. Both are registered in the iOS icon catalog.
- `google-play-icon.png`: 512×512, 32-bit RGBA sRGB PNG, opaque artwork, below 1 MB. This is the Play Console listing upload; Android launcher assets are separate.
- `logo.svg`: editable full-color vector artwork. `logo-foreground.png`: transparent symbol for other brand uses.
- `logo-badge.png`: rounded, transparent-corner presentation for the native iOS launch screen. Rounded presentation images are not used as store icon uploads.
- `logo-preview.png`: compact presentation preview.

Android uses separate 108 dp vector background/foreground layers in `mipmap-anydpi-v26`. All meaningful foreground artwork fits inside the central 66 dp safe area. `mipmap-anydpi-v33` includes a white monochrome layer for themed icons. The OS controls the adaptive mask. Density-specific PNG fallbacks are also generated.

iOS keeps opaque square store/master artwork; the system applies its own app-icon mask. Xcode's asset compiler validates the default/dark/tinted catalog. The static native launch logo and Flutter launch/onboarding branding use the same mark. No new package or network dependency was added.

References checked 18 October 2026:

- [Apple app icon guidance](https://developer.apple.com/design/human-interface-guidelines/app-icons)
- [Apple asset catalog configuration](https://developer.apple.com/documentation/xcode/configuring-your-app-icon)
- [Android adaptive icons and safe area](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive)
- [Google Play listing icon specifications](https://developer.android.com/distribute/google-play/resources/icon-design-specifications)

The current asset-catalog implementation supports the existing iOS 16 minimum.
