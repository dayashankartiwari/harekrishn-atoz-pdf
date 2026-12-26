import 'package:flutter/widgets.dart';

import 'sf_icons.dart';
import 'tokens.dart';

/// One row of a popup menu: the icon, then the label. A [danger] row (Delete) is red.
class MenuRow extends StatelessWidget {
  const MenuRow(this.icon, this.label, {super.key, this.danger = false, this.filled = false});

  final String icon;
  final String label;
  final bool danger;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppTokens.of(context).destructive : null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SfIcon(icon, size: 20, color: color, filled: filled),
        const SizedBox(width: 12),
        Flexible(child: Text(label, style: danger ? TextStyle(color: color) : null)),
      ],
    );
  }
}
