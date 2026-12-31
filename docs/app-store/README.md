# App Store images

The text for App Store Connect, the privacy answers and the notes for Apple's reviewer are in [listing.md](listing.md).

Image sizes checked against Apple's documentation on December 26, 2026.

| Files | Size | Where in App Store Connect |
| --- | --- | --- |
| `iphone-1` to `iphone-6` | 1320 × 2868 | iPhone, large display |
| `watch-1` to `watch-3` | 416 × 496 | Apple Watch Series 10 or later |
| `qr-app.png` | 1184 × 1184 | Print and social posts, not App Store Connect |

The app icon is `apps/ios/Workfreak/Assets.xcassets/AppIcon.appiconset/AppIcon.png`, 1024 × 1024. The app is built for iPhone, so it needs no iPad images. It still opens on an iPad, in a window.

- The images are in English and from December 30, 2026. The screens are the real app with made-up numbers, taken in the simulator. The assistant's replies and the watch's heart rate and calories are made up too, because the simulator has neither. Never use someone's real data here.
- Upload the watch images only with a build that contains the watch app.
- App Store Connect does not list Serbian as a language for the app description. Use English there.
- The QR code points to `workfreak.me/app`. See [apps/web/README.md](../../apps/web/README.md) for how to switch it to the App Store.
