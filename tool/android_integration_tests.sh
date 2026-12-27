#!/usr/bin/env bash
# The emulator the CI action starts has no camera. Start it again with the virtual scene camera, and install the
# app with its permissions granted, so the camera tests can run without answering the permission questions.
adb emu kill || true
sleep 8
SDK="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
nohup "$SDK/emulator/emulator" -avd test -no-window -gpu swiftshader_indirect -no-snapshot -noaudio -no-boot-anim -camera-back virtualscene -camera-front none > emulator.log 2>&1 &
adb wait-for-device
until [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = "1" ]; do sleep 3; done
adb shell input keyevent 82
flutter build apk --debug --target-platform android-x64
adb install -r -g build/app/outputs/flutter-apk/app-debug.apk

# The emulator sometimes goes offline while Flutter collects the result, so Flutter's own exit code is not reliable.
# This passes only when every expected test is listed as passed and no test is listed as failed.
flutter test integration_test/app_every_screen_test.dart --no-uninstall 2>&1 | tee test.out
status=0
for name in "app starts on My Files" "Tools screen shows every tool" "Settings screen opens" "Math solver gives the right answers" "every language has a translation" "camera: X closes the camera" "camera: Back button closes the camera" "camera: tick opens the editor" "ID card: Front only goes to the editor" "welcome tour: Continue through every slide" "Edit page: Refine, Size and Smart open and work" "Count page counts discs in a photo" "Document menu: every row is on one small list"; do
  grep -q "✅ $name" test.out || { echo "MISSING or not passed: $name"; status=1; }
done
if grep -q "❌" test.out; then echo "A test failed"; status=1; fi
exit $status
