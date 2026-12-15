# Harekrishn AtoZ PDF (Android)

Scan, import, edit, mask, lock, translate and export PDFs. Everything runs on the phone.

Same Flutter code as the iOS repo. This repo keeps only the `android/` platform folder.

## Build

1. Install Flutter 3.50 and the Android SDK, and use JDK 17.
2. `flutter pub get`
3. Debug: `flutter run`
4. Release: create a signing key and `~/Android/keys/key.properties` (storePassword, keyPassword, keyAlias, storeFile), then `flutter build apk --release --split-per-abi` or `flutter build appbundle --release`.

Keep the signing key and `key.properties` out of git. They are in `.gitignore`.

## Notes

- Application id: `com.harekrishn.atozpdf`
- The `lintVital` tasks are switched off in `android/build.gradle.kts` because Android lint crashes on `image_picker_android`.
