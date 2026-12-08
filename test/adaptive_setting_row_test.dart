import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/widgets/adaptive_setting_row.dart';

Widget _row(double width) {
  final value = ValueNotifier<String>('a');
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: AdaptiveSettingRow(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text('Network Request Timeout'), Text('How long to wait before giving up')],
                ),
              ),
              const SizedBox(width: 12),
              ValueListenableBuilder<String>(
                valueListenable: value,
                builder: (context, current, _) => DropdownButton<String>(
                  isExpanded: true,
                  value: current,
                  items: const [
                    DropdownMenuItem(value: 'a', child: Text('A fairly long dropdown option label')),
                    DropdownMenuItem(value: 'b', child: Text('Short')),
                  ],
                  onChanged: (v) => value.value = v ?? current,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('narrow width stacks the dropdown below the label at full width', (tester) async {
    await tester.pumpWidget(_row(360));
    expect(tester.takeException(), isNull);
    final label = tester.getRect(find.text('Network Request Timeout'));
    final dropdown = tester.getRect(find.byType(DropdownButton<String>));
    expect(dropdown.top, greaterThanOrEqualTo(label.bottom));
    expect(dropdown.width, moreOrLessEquals(360));
  });

  testWidgets('wide width keeps one row with the dropdown capped at half', (tester) async {
    await tester.pumpWidget(_row(800));
    expect(tester.takeException(), isNull);
    final label = tester.getRect(find.text('Network Request Timeout'));
    final dropdown = tester.getRect(find.byType(DropdownButton<String>));
    expect(dropdown.left, greaterThan(label.right));
    expect(dropdown.width, lessThanOrEqualTo(400));
    expect(dropdown.width, greaterThan(0));
  });

  testWidgets('dropdown still opens and selects in both layouts', (tester) async {
    for (final width in [360.0, 800.0]) {
      await tester.pumpWidget(_row(width));
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Short').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Short'), findsOneWidget);
    }
  });
}
