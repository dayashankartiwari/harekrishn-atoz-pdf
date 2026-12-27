import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n.dart';

/// Shown at once while a page is being built from the pictures just taken, so the screen never looks stuck.
class MakingPageScreen extends StatelessWidget {
  const MakingPageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Scaffold(
      backgroundColor: tk.canvas,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: tk.primary),
            const SizedBox(height: AppSpace.s16),
            Text(t('makingPage'), style: AppType.section(context)),
            const SizedBox(height: 4),
            Text(t('fewSeconds'), style: TextStyle(fontSize: 13, color: tk.textSupporting)),
          ],
        ),
      ),
    );
  }
}
