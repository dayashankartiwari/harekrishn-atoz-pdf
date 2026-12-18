import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf_maker/design/startup_splash.dart';
import 'package:pdf_maker/library_page.dart';
import 'package:pdf_maker/main.dart' show buildAppTheme;

Future<void> _shot(IntegrationTestWidgetsFlutterBinding binding, String name) async {
  await binding.convertFlutterSurfaceToImage();
  await binding.takeScreenshot('phase7/$name');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Verify Light/Dark Scantra startup & cold-start routing to My Files', (tester) async {
    // 1. Light startup (#FAFAFD)
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: const MediaQuery(
          data: MediaQueryData(platformBrightness: Brightness.light),
          child: StartupSplashScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await _shot(binding, '01_startup');

    // 2. Dark startup (#16171C)
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.dark),
        home: const MediaQuery(
          data: MediaQueryData(platformBrightness: Brightness.dark),
          child: StartupSplashScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await _shot(binding, '01b_startup_dark');

    // 3. Cold-start StartupHost -> My Files (LibraryPage)
    await tester.pumpWidget(const StartupHost());
    await tester.pumpAndSettle(const Duration(seconds: 3));
    expect(find.byType(LibraryPage), findsOneWidget);
  });
}
