import 'package:flutter/material.dart';

/// A settings row: `[Expanded(label), spacer, dropdown]`, where the dropdown sets `isExpanded: true`.
/// On narrow phones the dropdown drops below the label at full width, so long dropdown values never
/// squeeze the label into a one-word-per-line column.
class AdaptiveSettingRow extends StatelessWidget {
  static const double _stackBelowWidth = 480;

  final List<Widget> children;
  final MainAxisAlignment mainAxisAlignment;

  const AdaptiveSettingRow({
    super.key,
    required this.children,
    this.mainAxisAlignment = MainAxisAlignment.start,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final first = children.first;
        final control = children.last;
        if (constraints.maxWidth >= _stackBelowWidth) {
          // The control is an expanding dropdown: size it to its widest item, capped at half the row.
          return Row(
            mainAxisAlignment: mainAxisAlignment,
            children: [
              ...children.sublist(0, children.length - 1),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth / 2),
                child: IntrinsicWidth(child: control),
              ),
            ],
          );
        }
        final info = first is Expanded ? first.child : first;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            info,
            const SizedBox(height: 4),
            control,
          ],
        );
      },
    );
  }
}
