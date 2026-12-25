# Screenshot asset status

## Ready for distribution

- `public/screenshots/apple/iphone/ko/01.png` through `05.png`
- `public/screenshots/apple/ipad/ko/01.png` through `05.png`
- `public/screenshots/android/phone/ko/01.png` through `05.png`

The iPhone files are the approved real Korean captures copied from the parent
checkout. The Android files are direct `adb exec-out screencap` captures from
the Moldo Flutter app running on a Pixel 5 API 35 Android emulator (Android 15,
standard Google Play ARM64 system image, 1080x2340 at 440 dpi) with `ENV=mock`.
The standard image replaces an earlier pre-release 16 KB-page system image
whose SystemUI clipped the status-bar clock and icons. The mock build uses the
production widgets and disclosed local sample data; it does not authenticate
as a real user.

The iPad files are direct `simctl io screenshot` captures from the production
Flutter widgets in a dedicated `Moldo Store iPad 13 QA` simulator: iPad Pro
13-inch (M5), iOS 26.4, portrait, 2064x2752, debug `ENV=mock`. The five states
are timer home, expanded focus/random-break setup, Moldo Square, garden, and
records. The isolated simulator was created for this capture run; no existing
iPhone app installation was replaced. The source files include the complete
iPad status bar and are not resized phone captures. Apple's current official
App Store Connect screenshot specification lists 2064x2752 and 2048x2732 as
accepted portrait sizes for the 13-inch display; the M5 simulator used here
natively produces 2064x2752. Reference:
https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications

## English marketing deck limitation

- `public/screenshots/apple/iphone/en/01.png` through `05.png`
- `public/screenshots/apple/ipad/en/01.png` through `05.png`
- `public/screenshots/android/phone/en/01.png` through `05.png`

These intentionally mirror each platform's authentic Korean captures. Moldo's
target production widgets retain Korean copy even when the app locale is
English, so a truthful all-English in-app capture is not currently possible
without out-of-scope product localization. The English deck and PNG exports
localize the marketing headlines and labels only; the framed in-app UI remains
Korean. No translated UI was fabricated or image-edited.
