import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  await integrationDriver(
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      final path = name.startsWith('phase7/')
          ? 'docs/v2/phase7-runtime-screenshots/${name.substring('phase7/'.length)}.png'
          : name.startsWith('phase6_1/')
              ? 'docs/v2/phase6-1-runtime-screenshots/${name.substring('phase6_1/'.length)}.png'
              : name.startsWith('phase6/')
                  ? 'docs/v2/phase6-runtime-screenshots/${name.substring('phase6/'.length)}.png'
                  : 'docs/v2/runtime-screenshots/$name.png';
      final out = File(path);
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync(bytes);
      return true;
    },
  );
}
