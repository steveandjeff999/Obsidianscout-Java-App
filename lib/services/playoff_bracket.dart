import 'dart:math' as math;

/// The double-elimination playoff bracket: who plays whom, what has happened, and how likely each alliance is to win it.
/// Same rules as the website's static/js/services/playoff-bracket.js; both are checked against
/// test/fixtures/playoff-bracket-cases.json, so change them together.

class BracketTeam {
  final int teamNumber;
  final String? nickname;

  /// Counted in the alliance's score; the rest are reserves.
  final bool playing;
  const BracketTeam(this.teamNumber, {this.nickname, this.playing = true});

  factory BracketTeam.fromJson(Map<String, dynamic> j) =>
      BracketTeam((j['teamNumber'] as num).toInt(), nickname: j['nickname']?.toString(), playing: j['playing'] != false);
}

class BracketAlliance {
  final int seed;
  final List<BracketTeam> teams;
  final double score;
  final double scoreSd;
  const BracketAlliance({required this.seed, required this.teams, required this.score, required this.scoreSd});

  factory BracketAlliance.fromJson(Map<String, dynamic> j) => BracketAlliance(
        seed: (j['seed'] as num).toInt(),
        teams: [for (final t in j['teams'] as List? ?? const []) BracketTeam.fromJson(Map<String, dynamic>.from(t as Map))],
        score: (j['score'] as num).toDouble(),
        scoreSd: (j['scoreSd'] as num).toDouble(),
      );
}

class BracketResult {
  final String compLevel;
  final int time;
  final int setNumber;
  final int matchNumber;
  final List<int> red;
  final List<int> blue;
  final int redScore;
  final int blueScore;

  /// 'red' or 'blue' when the event named a winner, which settles a tied score.
  final String? winner;
  const BracketResult({
    required this.compLevel,
    required this.time,
    required this.setNumber,
    required this.matchNumber,
    required this.red,
    required this.blue,
    required this.redScore,
    required this.blueScore,
    this.winner,
  });

  factory BracketResult.fromJson(Map<String, dynamic> j) {
    int whole(String key) => (j[key] as num?)?.toInt() ?? 0;
    List<int> robots(String key) => [for (final n in j[key] as List? ?? const []) (n as num).toInt()];
    return BracketResult(
      compLevel: j['compLevel']?.toString() ?? '',
      time: whole('time'),
      setNumber: whole('setNumber'),
      matchNumber: whole('matchNumber'),
      red: robots('red'),
      blue: robots('blue'),
      redScore: whole('redScore'),
      blueScore: whole('blueScore'),
      winner: j['winner']?.toString(),
    );
  }
}

/// Where a side of a match comes from: a seed, or the winner or loser of an earlier match.
class BracketSource {
  final int? seed;
  final String? winnerOf;
  final String? loserOf;
  const BracketSource.seed(int this.seed)
      : winnerOf = null,
        loserOf = null;
  const BracketSource.won(String this.winnerOf)
      : seed = null,
        loserOf = null;
  const BracketSource.lost(String this.loserOf)
      : seed = null,
        winnerOf = null;
}

enum BracketSide { upper, lower, finals }

enum BracketStatus { played, picked, open }

class BracketSpec {
  final String id;
  final BracketSide side;
  final int round;
  final BracketSource a;
  final BracketSource b;
  const BracketSpec(this.id, this.side, this.round, this.a, this.b);
}

class BracketMatch {
  final BracketSpec spec;

  /// The alliances in it, or null while undecided (or for a bye).
  final BracketAlliance? a;
  final BracketAlliance? b;

  /// The alliances shown depend on a favourite winning an earlier open match.
  final bool projected;

  /// At most one alliance can ever be here.
  bool bye = false;
  BracketStatus status = BracketStatus.open;

  /// Decided by a result or a pick, else the favourite.
  BracketAlliance? winner;
  BracketAlliance? loser;

  /// a's chance of winning the match (the series, for the final).
  double? chance;

  /// Wins still needed by a and by b.
  List<int>? needs;

  /// Results used, as (a's score, b's score). None when only the next match shows who won.
  final List<({int a, int b})> games = [];
  BracketMatch(this.spec, this.a, this.b, this.projected);

  String get id => spec.id;
  BracketSide get side => spec.side;
}

class BracketOdds {
  final int seed;
  double reachesFinal = 0;
  double title = 0;
  BracketOdds(this.seed);
}

const _u = BracketSide.upper;
const _l = BracketSide.lower;

// FRC events play the eight-alliance bracket and leave byes for missing alliances (2026 game manual, 10.6), and
// four-division championships play a four-alliance one (11.4). FTC has a bracket for each of 2, 4, 6 and 8 alliances
// (game manual, 13.7). Match ids are the official match numbers.

/// Missing seeds are byes.
const _eight = [
  BracketSpec('1', _u, 1, BracketSource.seed(1), BracketSource.seed(8)),
  BracketSpec('2', _u, 1, BracketSource.seed(4), BracketSource.seed(5)),
  BracketSpec('3', _u, 1, BracketSource.seed(2), BracketSource.seed(7)),
  BracketSpec('4', _u, 1, BracketSource.seed(3), BracketSource.seed(6)),
  BracketSpec('5', _l, 2, BracketSource.lost('1'), BracketSource.lost('2')),
  BracketSpec('6', _l, 2, BracketSource.lost('3'), BracketSource.lost('4')),
  BracketSpec('7', _u, 2, BracketSource.won('1'), BracketSource.won('2')),
  BracketSpec('8', _u, 2, BracketSource.won('3'), BracketSource.won('4')),
  BracketSpec('9', _l, 3, BracketSource.lost('7'), BracketSource.won('6')),
  BracketSpec('10', _l, 3, BracketSource.lost('8'), BracketSource.won('5')),
  BracketSpec('11', _u, 4, BracketSource.won('7'), BracketSource.won('8')),
  BracketSpec('12', _l, 4, BracketSource.won('10'), BracketSource.won('9')),
  BracketSpec('13', _l, 5, BracketSource.lost('11'), BracketSource.won('12')),
  BracketSpec('F', BracketSide.finals, 6, BracketSource.won('11'), BracketSource.won('13')),
];

/// FTC only.
const _six = [
  BracketSpec('1', _u, 1, BracketSource.seed(4), BracketSource.seed(5)),
  BracketSpec('2', _u, 1, BracketSource.seed(3), BracketSource.seed(6)),
  BracketSpec('3', _u, 2, BracketSource.seed(1), BracketSource.won('1')),
  BracketSpec('4', _u, 2, BracketSource.seed(2), BracketSource.won('2')),
  BracketSpec('5', _l, 3, BracketSource.lost('3'), BracketSource.lost('2')),
  BracketSpec('6', _l, 3, BracketSource.lost('4'), BracketSource.lost('1')),
  BracketSpec('7', _u, 4, BracketSource.won('3'), BracketSource.won('4')),
  BracketSpec('8', _l, 4, BracketSource.won('6'), BracketSource.won('5')),
  BracketSpec('9', _l, 5, BracketSource.lost('7'), BracketSource.won('8')),
  BracketSpec('F', BracketSide.finals, 6, BracketSource.won('7'), BracketSource.won('9')),
];

/// The four-division championship bracket in FRC, also used for a board with up to four alliances.
const _frcFour = [
  BracketSpec('1', _u, 1, BracketSource.seed(1), BracketSource.seed(4)),
  BracketSpec('2', _u, 1, BracketSource.seed(2), BracketSource.seed(3)),
  BracketSpec('3', _u, 2, BracketSource.won('1'), BracketSource.won('2')),
  BracketSpec('4', _l, 2, BracketSource.lost('1'), BracketSource.lost('2')),
  BracketSpec('5', _l, 3, BracketSource.lost('3'), BracketSource.won('4')),
  BracketSpec('F', BracketSide.finals, 4, BracketSource.won('3'), BracketSource.won('5')),
];

/// FTC numbers matches 3 and 4 the other way round.
const _four = [
  BracketSpec('1', _u, 1, BracketSource.seed(1), BracketSource.seed(4)),
  BracketSpec('2', _u, 1, BracketSource.seed(2), BracketSource.seed(3)),
  BracketSpec('3', _l, 2, BracketSource.lost('1'), BracketSource.lost('2')),
  BracketSpec('4', _u, 2, BracketSource.won('1'), BracketSource.won('2')),
  BracketSpec('5', _l, 3, BracketSource.lost('4'), BracketSource.won('3')),
  BracketSpec('F', BracketSide.finals, 4, BracketSource.won('4'), BracketSource.won('5')),
];
const _two = [BracketSpec('F', BracketSide.finals, 1, BracketSource.seed(1), BracketSource.seed(2))];

const _levelRank = {'ef': 0, 'qf': 1, 'playoff': 1, 'sf': 2, 'f': 3};

double _normalCdf(double z) {
  final t = 1 / (1 + 0.2316419 * z.abs());
  final tail = 0.3989422804014327 *
      math.exp(-z * z / 2) *
      t *
      (0.319381530 + t * (-0.356563782 + t * (1.781477937 + t * (-1.821255978 + t * 1.330274429))));
  return z >= 0 ? 1 - tail : tail;
}

/// One event's bracket: its alliances, the results so far, and the winners the viewer picked (match id to seed).
class PlayoffBracket {
  final List<BracketAlliance> alliances;
  final List<BracketResult> results;
  final Map<String, int> picks;

  /// Match id to the seed already seen in its next match, which shows who won before (or without) a decisive score.
  final Map<String, int> winners;

  /// The official bracket when the schedule shows it: FRC can play four alliances in either of two brackets.
  final int? size;
  final bool isFtc;
  PlayoffBracket({
    required this.alliances,
    this.results = const [],
    this.picks = const {},
    this.winners = const {},
    this.size,
    this.isFtc = false,
  });

  late final Map<int, BracketAlliance> _bySeed = {for (final a in alliances) a.seed: a};
  late final List<BracketSpec> _specs = _structure();

  List<BracketSpec> _structure() {
    final top = size ?? alliances.fold<int>(0, (most, a) => math.max(most, a.seed));
    if (isFtc && top <= 2) return _two;
    if (isFtc && top > 4 && top <= 6) return _six;
    return top > 4 ? _eight : (isFtc ? _four : _frcFour);
  }

  /// Wins needed in the final, [upper bracket side, lower bracket side]. FRC plays to two wins. In FTC an alliance is
  /// out after two losses, so the side that hasn't lost yet needs only one, unless the final is the whole bracket.
  List<int> get _finalNeeds => isFtc && _specs.length > 1 ? const [1, 2] : const [2, 2];

  /// The chance alliance [a] beats alliance [b] in one match.
  static double winChance(BracketAlliance a, BracketAlliance b) {
    final sd = math.sqrt(a.scoreSd * a.scoreSd + b.scoreSd * b.scoreSd);
    return sd > 0 ? _normalCdf((a.score - b.score) / sd) : 0.5;
  }

  /// The chance of taking a series when one side still needs [needA] wins, the other [needB], winning each match with [p].
  static double seriesChance(double p, int needA, int needB) {
    if (needA <= 0) return 1;
    if (needB <= 0) return 0;
    return p * seriesChance(p, needA - 1, needB) + (1 - p) * seriesChance(p, needA, needB - 1);
  }

  /// True when most of a side's robots are on this alliance, which allows for a substitute from outside it.
  static bool _isSide(List<int> robots, BracketAlliance alliance) {
    final hits = robots.where((n) => alliance.teams.any((t) => t.teamNumber == n)).length;
    return hits > 0 && hits * 2 >= robots.length;
  }

  /// Takes the earliest unused result between two alliances out of [pool].
  static ({int a, int b, int lead})? _takeResult(List<BracketResult> pool, BracketAlliance a, BracketAlliance b) {
    for (var i = 0; i < pool.length; i++) {
      final r = pool[i];
      final straight = _isSide(r.red, a) && _isSide(r.blue, b);
      if (!straight && !(_isSide(r.red, b) && _isSide(r.blue, a))) continue;
      pool.removeAt(i);
      final a1 = straight ? r.redScore : r.blueScore, b1 = straight ? r.blueScore : r.redScore;
      return (a: a1, b: b1, lead: r.winner == null ? a1 - b1 : ((r.winner == 'red') == straight ? 1 : -1));
    }
    return null;
  }

  static int _playOrder(BracketResult a, BracketResult b) {
    final byLevel = (_levelRank[a.compLevel] ?? 1).compareTo(_levelRank[b.compLevel] ?? 1);
    if (byLevel != 0) return byLevel;
    final byTime = a.time != 0 && b.time != 0 ? a.time.compareTo(b.time) : 0;
    if (byTime != 0) return byTime;
    final bySet = a.setNumber.compareTo(b.setNumber);
    return bySet != 0 ? bySet : a.matchNumber.compareTo(b.matchNumber);
  }

  /// Fills in the bracket, in playing order.
  late final List<BracketMatch> matches = _resolve();

  List<BracketMatch> _resolve() {
    final pool = List.of(results)..sort(_playOrder);
    final done = <String, BracketMatch>{};

    ({BracketAlliance? alliance, bool projected}) entrant(BracketSource source) {
      if (source.seed != null) return (alliance: _bySeed[source.seed], projected: false);
      final m = done[source.winnerOf ?? source.loserOf]!;
      return (
        alliance: source.winnerOf != null ? m.winner : m.loser,
        projected: m.projected || (m.status == BracketStatus.open && !m.bye),
      );
    }

    for (final spec in _specs) {
      final ea = entrant(spec.a), eb = entrant(spec.b);
      final m = BracketMatch(spec, ea.alliance, eb.alliance, ea.projected || eb.projected);
      done[spec.id] = m;
      final a = m.a, b = m.b;
      if (a == null || b == null) {
        m.bye = true;
        m.winner = a ?? b;
        continue;
      }
      var [needA, needB] = spec.side == BracketSide.finals ? _finalNeeds : const [1, 1];
      // A result only counts once both alliances really got here, not while one is a guess.
      while (!m.projected && needA > 0 && needB > 0) {
        final game = _takeResult(pool, a, b);
        if (game == null) break;
        m.games.add((a: game.a, b: game.b));
        if (game.lead > 0) {
          needA--;
        } else if (game.lead < 0) {
          needB--;
        }
      }
      if (!m.projected && needA > 0 && needB > 0) {
        if (winners[spec.id] == a.seed) {
          needA = 0;
        } else if (winners[spec.id] == b.seed) {
          needB = 0;
        }
      }
      final chance = seriesChance(winChance(a, b), needA, needB);
      m.chance = chance;
      m.needs = [needA, needB];
      final picked = picks[spec.id];
      if (needA == 0 || needB == 0) {
        m.status = BracketStatus.played;
        m.winner = needA == 0 ? a : b;
      } else if (picked == a.seed || picked == b.seed) {
        m.status = BracketStatus.picked;
        m.winner = picked == a.seed ? a : b;
      } else {
        m.winner = chance >= 0.5 ? a : b;
      }
      m.loser = identical(m.winner, a) ? b : a;
    }
    return done.values.toList();
  }

  /// Each alliance's chance of reaching the final and of winning, best first, by adding up every way the open matches
  /// can go (at most 2^13), so the numbers don't change between visits as a random simulation's would.
  List<BracketOdds> odds() {
    final totals = {for (final a in alliances) a.seed: BracketOdds(a.seed)};
    if (alliances.length < 2) return totals.values.toList();
    final known = {
      for (final m in matches)
        if (m.status != BracketStatus.open && !m.projected) m.id: m.winner!.seed,
    };
    final finalMatch = matches.last;
    final through = <String, BracketAlliance?>{};
    final losers = <String, BracketAlliance?>{};
    final chances = <int, double>{};
    BracketAlliance? from(BracketSource s) =>
        s.seed != null ? _bySeed[s.seed] : (s.winnerOf != null ? through[s.winnerOf] : losers[s.loserOf]);

    void walk(int i, double weight) {
      final spec = _specs[i];
      final a = from(spec.a), b = from(spec.b);
      final isFinal = spec.side == BracketSide.finals;
      if (isFinal) {
        if (a != null) totals[a.seed]!.reachesFinal += weight;
        if (b != null) totals[b.seed]!.reachesFinal += weight;
      }
      void settle(BracketAlliance? winner, BracketAlliance? loser, double w) {
        if (w <= 0) return;
        if (isFinal) {
          if (winner != null) totals[winner.seed]!.title += w;
          return;
        }
        through[spec.id] = winner;
        losers[spec.id] = loser;
        walk(i + 1, w);
      }

      if (a == null || b == null) return settle(a ?? b, null, weight);
      final chosen = known[spec.id] ?? picks[spec.id];
      if (chosen == a.seed) return settle(a, b, weight);
      if (chosen == b.seed) return settle(b, a, weight);
      var p = chances.putIfAbsent(a.seed * 100 + b.seed, () => winChance(a, b));
      if (isFinal) {
        final underway = !finalMatch.projected && finalMatch.needs != null;
        p = underway ? finalMatch.chance! : seriesChance(p, _finalNeeds[0], _finalNeeds[1]);
      }
      settle(a, b, weight * p);
      settle(b, a, weight * (1 - p));
    }

    walk(0, 1);
    return totals.values.toList()
      ..sort((x, y) => y.title != x.title ? y.title.compareTo(x.title) : x.seed.compareTo(y.seed));
  }
}
