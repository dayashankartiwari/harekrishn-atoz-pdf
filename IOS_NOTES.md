# iOS notes: Harekrishn AtoZ PDF

The Flutter code is shared with Android. Only the iOS build needs a Mac.

## What is already done for iOS

- App name set in ios/Runner/Info.plist (Harekrishn AtoZ PDF).
- Permission texts added in Info.plist: camera, photo library, Face ID.
- Scanner uses Apple's own document scanner on iOS (via cunning_document_scanner).
- OCR uses Apple's text recognition on iOS (via google_mlkit_text_recognition).
- PDF rendering for import uses pdfrx (PDFium), same code as Android.

## What you need on the MacBook

1. macOS with Xcode installed (App Store). Open Xcode once and accept the licence.
2. Command line tools: `xcode-select --install`
3. CocoaPods: `sudo gem install cocoapods` (or `brew install cocoapods`)
4. Flutter SDK 3.50.x (same as this machine): `git clone -b stable https://github.com/flutter/flutter.git ~/flutter`
   then add `~/flutter/bin` to PATH.
5. Copy the whole ~/pdf-maker folder to the Mac (USB, AirDrop or scp). Do not copy the build folder.
6. In the project folder:
   ```
   flutter pub get
   cd ios && pod install && cd ..
   flutter doctor
   ```
7. Run on a real iPhone (camera scan does not work in the simulator):
   - Connect iPhone, trust the Mac, switch on Developer Mode (Settings > Privacy & Security).
   - `open ios/Runner.xcworkspace`
   - In Xcode: Runner target > Signing & Capabilities > Team: choose your Apple ID (free account works).
   - Change Bundle Identifier from com.harekrishn.atozpdf to something unique, for example com.yourname.harekrishnatozpdf.
   - `flutter run --release` or press Run in Xcode.

## Things to check on iOS

| Item | What to look for |
|---|---|
| Minimum iOS | Plugins may need iOS 15 or newer. If pod install complains, set `platform :ios, '15.0'` in ios/Podfile. |
| Free Apple ID | App stops working after 7 days and must be reinstalled from Xcode. Paid developer account (about 99 USD a year) lasts a year and allows TestFlight for family. |
| Family sharing | Easiest is TestFlight (needs paid account). Without it, each family phone must be cabled to the Mac. |
| Face ID | NSFaceIDUsageDescription is already in Info.plist. |
| Share sheet on iPad | May need a popover anchor if you test on iPad. |
| App icon | Still the Flutter default. Replace in ios/Runner/Assets.xcassets/AppIcon.appiconset. |


## Updates (v1.0.12)

- The Podfile is created by Flutter the first time you run `flutter build ios --no-codesign`. Run that once, then `cd ios && pod install`.
- Minimum iOS is now 15.5 (text recognition and translation plugins need it). If pod install asks for more, raise `IPHONEOS_DEPLOYMENT_TARGET` and the Podfile platform together.
- New in the app since the first note: 16 languages, dark and light theme, Safe folder (uses Face ID or passcode), Fresh look filter, Word-style editor with bundled Noto fonts (assets/fonts), file size choice for PDF.
- Not testable here and needs a real iPhone: camera, scanner, Face ID Safe, ML Kit text recognition, translation, handwriting.
- Apple App Store release needs the paid developer account and a privacy policy. Ads (later) need the app tracking text in Info.plist.
