#!/usr/bin/env bash
# The emulator sometimes goes offline while Flutter collects the result, so Flutter's own exit code is not reliable.
# This passes only when every expected test is listed as passed and no test is listed as failed.
flutter test integration_test/app_every_screen_test.dart --no-uninstall 2>&1 | tee test.out
status=0
for name in "app starts on My Files" "Tools screen shows every tool" "Settings screen opens" "Math solver gives the right answers" "every language has a translation"; do
  grep -q "✅ $name" test.out || { echo "MISSING or not passed: $name"; status=1; }
done
if grep -q "❌" test.out; then echo "A test failed"; status=1; fi
exit $status
