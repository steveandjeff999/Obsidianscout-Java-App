import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/services/playoff_bracket.dart';

/// The same cases the website's bracket is checked against (src/test/resources/playoff-bracket-cases.json there).
void main() {
  final cases = (jsonDecode(File('test/fixtures/playoff-bracket-cases.json').readAsStringSync()) as Map)['cases'] as List;
  Map<String, int> seeds(Object? raw) => {for (final e in (raw as Map? ?? const {}).entries) '${e.key}': (e.value as num).toInt()};
  List<Map<String, dynamic>> rows(Object? raw) => [for (final r in raw as List? ?? const []) Map<String, dynamic>.from(r as Map)];

  for (final c in cases.cast<Map<String, dynamic>>()) {
    test(c['name'] as String, () {
      final bracket = PlayoffBracket(
        alliances: [for (final a in rows(c['alliances'])) BracketAlliance.fromJson(a)],
        results: [for (final r in rows(c['results'])) BracketResult.fromJson(r)],
        picks: seeds(c['picks']),
        winners: seeds(c['winners']),
        size: (c['size'] as num?)?.toInt(),
        isFtc: c['isFtc'] == true,
      );
      final expected = c['expected'] as Map<String, dynamic>;
      final matches = rows(expected['matches']);
      expect(bracket.matches.length, matches.length);
      for (final (i, want) in matches.indexed) {
        final m = bracket.matches[i];
        expect(
          [m.id, m.a?.seed, m.b?.seed, m.status.name, m.winner?.seed, m.projected, m.bye, [for (final g in m.games) [g.a, g.b]]],
          [for (final key in ['id', 'a', 'b', 'status', 'winner', 'projected', 'bye', 'games']) want[key]],
        );
        if (want['chance'] == null) {
          expect(m.chance, isNull);
        } else {
          expect(m.chance, closeTo(want['chance'] as num, 2e-6));
        }
      }
      final odds = expected['odds'] as List;
      final got = bracket.odds();
      expect(got.map((o) => o.seed), odds.map((o) => (o as List)[0]));
      for (final (i, want) in odds.cast<List>().indexed) {
        expect(got[i].reachesFinal, closeTo(want[1] as num, 2e-6));
        expect(got[i].title, closeTo(want[2] as num, 2e-6));
      }
    });
  }
}
