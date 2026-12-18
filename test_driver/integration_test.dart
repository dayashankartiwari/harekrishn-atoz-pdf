import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  await integrationDriver(
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      final out = File('docs/v2/runtime-screenshots/$name.png');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes);
      return true;
    },
  );
}
