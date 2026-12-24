import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/theme/obsidian_tokens.dart';
import 'package:obsidianscout_app/theme/obsidian_ui_theme.dart';
import 'package:obsidianscout_app/widgets/poster_print_overlay.dart';
import 'package:obsidianscout_app/widgets/poster_masthead.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => ObsidianTokens.uiStyle = ObsidianUiStyle.frosted);

  test('interface style uses the website storage keys and defaults to frosted', () {
    for (final style in ObsidianUiStyle.values) {
      expect(ObsidianUiStyle.fromStorage(style.storageKey), style);
    }
    expect(ObsidianUiStyle.fromStorage(null), ObsidianUiStyle.frosted);
    expect(ObsidianUiStyle.fromStorage('nonsense'), ObsidianUiStyle.frosted);
    expect(ObsidianUiStyle.fromStorage('standard'), ObsidianUiStyle.standard);
    expect(ObsidianUiStyle.frosted.isPoster, isFalse);
    expect(ObsidianUiStyle.frosted.isFrosted, isTrue);
    expect(ObsidianUiStyle.posterSheet.storageKey, 'poster-sheet');
    expect(ObsidianUiStyle.posterSoda.storageKey, 'poster-soda');
    expect(ObsidianUiStyle.standard.isPoster, isFalse);
  });

  test('standard style keeps the regular light theme', () {
    ObsidianTokens.uiStyle = ObsidianUiStyle.standard;
    final theme = ObsidianUITheme.lightTheme;
    expect(theme.scaffoldBackgroundColor, ObsidianTokens.light.bg);
    expect(theme.textTheme.displayLarge?.fontFamily, isNot(ObsidianTokens.fontPoster));
  });

  test('sheet-music print uses cream paper, display lettering and pill buttons', () {
    ObsidianTokens.uiStyle = ObsidianUiStyle.posterSheet;
    final theme = ObsidianUITheme.posterTheme;
    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, ObsidianTokens.posterSheet.bg);
    expect(theme.textTheme.displayLarge?.fontFamily, ObsidianTokens.fontPoster);
    final shape = theme.elevatedButtonTheme.style?.shape?.resolve({});
    expect(shape, isA<RoundedRectangleBorder>());
    expect(ObsidianUITheme.activeCustomTheme, isNull);
  });

  test('soda print puts the content on yellow under a green masthead', () {
    ObsidianTokens.uiStyle = ObsidianUiStyle.posterSoda;
    final theme = ObsidianUITheme.posterTheme;
    expect(theme.scaffoldBackgroundColor, ObsidianTokens.posterSoda.bg);
    expect(theme.appBarTheme.backgroundColor, const Color(0xFF153C28));
    expect(ObsidianTokens.posterMastheadTitle, const Color(0xFFF5CF2E));
  });

  testWidgets('poster overlay draws over the app without taking touches', (tester) async {
    ObsidianTokens.uiStyle = ObsidianUiStyle.posterSheet;
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ObsidianUITheme.posterTheme,
      builder: (context, child) => PosterPrintOverlay(child: child!),
      home: Scaffold(
        body: Center(child: ElevatedButton(onPressed: () => taps++, child: const Text('Go'))),
      ),
    ));
    await tester.tap(find.text('Go'));
    expect(taps, 1);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('poster masthead opens a section menu and goes to the chosen page', (tester) async {
    SharedPreferences.setMockInitialValues({});
    ObsidianTokens.uiStyle = ObsidianUiStyle.posterSheet;
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <int>[];
    await tester.pumpWidget(MaterialApp(
      theme: ObsidianUITheme.posterTheme,
      home: Scaffold(
        body: PosterMasthead(
          apiService: ApiService(),
          currentIndex: 0,
          isOnline: true,
          onSelectScreen: opened.add,
        ),
      ),
    ));
    // Section names are hand-set small capitals: first letter full size, the rest smaller capitals.
    final scouting = find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('IDEBAR.SECTION.SCOUTING'));
    expect(scouting, findsOneWidget);
    await tester.tap(scouting);
    await tester.pumpAndSettle();
    // The open menu lists the section's pages (the test has no translations, so keys show).
    expect(find.text('nav.pit_scout'), findsOneWidget);
    expect(find.text('nav.match_scout'), findsOneWidget);
    await tester.tap(find.text('nav.pit_scout'));
    await tester.pumpAndSettle();
    expect(opened, [2]);
    expect(find.text('nav.match_scout'), findsNothing);

    // Typing in the search box lists matching pages, and Enter opens the first.
    await tester.enterText(find.byType(TextField), 'pit');
    await tester.pump();
    expect(find.byType(ActionChip), findsWidgets);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(opened.length, 2);
  });
}
