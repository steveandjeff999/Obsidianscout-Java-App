// Models for the server's insight endpoints: the prediction explanation (part of
// MatchPredictionResponse), season stats (GET /api/team-season) and the pre-event checklist
// (GET /api/event-readiness).

double? _d(dynamic v) => v is num ? v.toDouble() : null;
int? _i(dynamic v) => v is num ? v.toInt() : null;
String? _s(dynamic v) => v?.toString();
List<Map<String, dynamic>> _maps(dynamic v) =>
    v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];

// ─── Prediction explanation ──────────────────────────────────────────────────

class PredictionSourceVerdict {
  /// scouted, epa, xP or opr.
  final String source;
  final double red;
  final double blue;

  /// red, blue or tie.
  final String favored;
  final double marginPct;

  const PredictionSourceVerdict({
    required this.source,
    required this.red,
    required this.blue,
    required this.favored,
    required this.marginPct,
  });

  factory PredictionSourceVerdict.fromJson(Map<String, dynamic> json) => PredictionSourceVerdict(
        source: _s(json['source']) ?? '',
        red: _d(json['red']) ?? 0,
        blue: _d(json['blue']) ?? 0,
        favored: _s(json['favored']) ?? 'tie',
        marginPct: _d(json['marginPct']) ?? 0,
      );

  Map<String, dynamic> toJson() =>
      {'source': source, 'red': red, 'blue': blue, 'favored': favored, 'marginPct': marginPct};
}

class PredictionTeamDriver {
  final int teamNumber;
  final String? teamKey;
  final String alliance;
  final double value;
  final double shareOfAlliance;
  final double vsOpponentAverage;

  const PredictionTeamDriver({
    required this.teamNumber,
    this.teamKey,
    required this.alliance,
    required this.value,
    required this.shareOfAlliance,
    required this.vsOpponentAverage,
  });

  factory PredictionTeamDriver.fromJson(Map<String, dynamic> json) => PredictionTeamDriver(
        teamNumber: _i(json['teamNumber']) ?? 0,
        teamKey: _s(json['teamKey']),
        alliance: _s(json['alliance']) ?? '',
        value: _d(json['value']) ?? 0,
        shareOfAlliance: _d(json['shareOfAlliance']) ?? 0,
        vsOpponentAverage: _d(json['vsOpponentAverage']) ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'teamNumber': teamNumber,
        if (teamKey != null) 'teamKey': teamKey,
        'alliance': alliance,
        'value': value,
        'shareOfAlliance': shareOfAlliance,
        'vsOpponentAverage': vsOpponentAverage,
      };
}

class PredictionCaution {
  final String kind;
  final int? teamNumber;
  final String? teamKey;
  final String? source;
  final double? value;

  const PredictionCaution({required this.kind, this.teamNumber, this.teamKey, this.source, this.value});

  factory PredictionCaution.fromJson(Map<String, dynamic> json) => PredictionCaution(
        kind: _s(json['kind']) ?? '',
        teamNumber: _i(json['teamNumber']),
        teamKey: _s(json['teamKey']),
        source: _s(json['source']),
        value: _d(json['value']),
      );

  Map<String, dynamic> toJson() => {
        'kind': kind,
        if (teamNumber != null) 'teamNumber': teamNumber,
        if (teamKey != null) 'teamKey': teamKey,
        if (source != null) 'source': source,
        if (value != null) 'value': value,
      };
}

class PredictionExplanation {
  /// red, blue, split, tie or none.
  final String consensus;

  /// high, medium or low.
  final String confidence;
  final String? primarySource;
  final List<PredictionSourceVerdict> sources;
  final Map<String, List<PredictionTeamDriver>> drivers;
  final List<PredictionCaution> cautions;

  const PredictionExplanation({
    required this.consensus,
    required this.confidence,
    this.primarySource,
    this.sources = const [],
    this.drivers = const {},
    this.cautions = const [],
  });

  factory PredictionExplanation.fromJson(Map<String, dynamic> json) {
    final rawDrivers = json['drivers'];
    final drivers = <String, List<PredictionTeamDriver>>{};
    if (rawDrivers is Map) {
      rawDrivers.forEach((key, value) {
        drivers[key.toString()] = _maps(value).map(PredictionTeamDriver.fromJson).toList();
      });
    }
    return PredictionExplanation(
      consensus: _s(json['consensus']) ?? 'none',
      confidence: _s(json['confidence']) ?? 'low',
      primarySource: _s(json['primarySource']),
      sources: _maps(json['sources']).map(PredictionSourceVerdict.fromJson).toList(),
      drivers: drivers,
      cautions: _maps(json['cautions']).map(PredictionCaution.fromJson).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'consensus': consensus,
        'confidence': confidence,
        if (primarySource != null) 'primarySource': primarySource,
        'sources': sources.map((s) => s.toJson()).toList(),
        'drivers': drivers.map((k, v) => MapEntry(k, v.map((d) => d.toJson()).toList())),
        'cautions': cautions.map((c) => c.toJson()).toList(),
      };
}

// ─── Season stats ────────────────────────────────────────────────────────────

class TeamSeasonRating {
  /// statbotics, match13 or ftcscout.
  final String source;

  /// epa, epa_auto, epa_teleop, epa_endgame, xp, opr, opr_auto, opr_teleop, opr_endgame.
  final String metric;
  final double value;
  final int? rank;
  final int? outOf;

  const TeamSeasonRating({required this.source, required this.metric, required this.value, this.rank, this.outOf});

  factory TeamSeasonRating.fromJson(Map<String, dynamic> json) => TeamSeasonRating(
        source: _s(json['source']) ?? '',
        metric: _s(json['metric']) ?? '',
        value: _d(json['value']) ?? 0,
        rank: _i(json['rank']),
        outOf: _i(json['outOf']),
      );
}

class TeamSeasonRank {
  /// world, country, state or district.
  final String scope;
  final int rank;
  final int? teamCount;
  final double? percentile;
  final String? label;

  const TeamSeasonRank({required this.scope, required this.rank, this.teamCount, this.percentile, this.label});

  factory TeamSeasonRank.fromJson(Map<String, dynamic> json) => TeamSeasonRank(
        scope: _s(json['scope']) ?? '',
        rank: _i(json['rank']) ?? 0,
        teamCount: _i(json['teamCount']),
        percentile: _d(json['percentile']),
        label: _s(json['label']),
      );
}

class TeamSeasonSummary {
  final int eventsPlayed;
  final int eventsScheduled;
  final int? wins;
  final int? losses;
  final int? ties;
  final double? winRate;
  final int? bestRank;
  final double? averageRank;
  final double? bestOpr;
  final double? averageOpr;
  final double? epaStart;
  final double? epaMax;
  final int scoutedMatches;
  final int scoutedEvents;
  final double? scoutedAveragePoints;
  final int awardCount;

  const TeamSeasonSummary({
    this.eventsPlayed = 0,
    this.eventsScheduled = 0,
    this.wins,
    this.losses,
    this.ties,
    this.winRate,
    this.bestRank,
    this.averageRank,
    this.bestOpr,
    this.averageOpr,
    this.epaStart,
    this.epaMax,
    this.scoutedMatches = 0,
    this.scoutedEvents = 0,
    this.scoutedAveragePoints,
    this.awardCount = 0,
  });

  factory TeamSeasonSummary.fromJson(Map<String, dynamic> json) => TeamSeasonSummary(
        eventsPlayed: _i(json['eventsPlayed']) ?? 0,
        eventsScheduled: _i(json['eventsScheduled']) ?? 0,
        wins: _i(json['wins']),
        losses: _i(json['losses']),
        ties: _i(json['ties']),
        winRate: _d(json['winRate']),
        bestRank: _i(json['bestRank']),
        averageRank: _d(json['averageRank']),
        bestOpr: _d(json['bestOpr']),
        averageOpr: _d(json['averageOpr']),
        epaStart: _d(json['epaStart']),
        epaMax: _d(json['epaMax']),
        scoutedMatches: _i(json['scoutedMatches']) ?? 0,
        scoutedEvents: _i(json['scoutedEvents']) ?? 0,
        scoutedAveragePoints: _d(json['scoutedAveragePoints']),
        awardCount: _i(json['awardCount']) ?? 0,
      );
}

class TeamSeasonEvent {
  final String eventKey;
  final String? name;
  final String? startDate;
  final String? endDate;
  final int? week;
  final String? type;

  /// upcoming, ongoing or completed.
  final String? status;
  final int? qualRank;
  final int? numTeams;
  final int? qualWins;
  final int? qualLosses;
  final int? qualTies;
  final double? rankingScore;
  final int? allianceNumber;

  /// 0 = captain, 1 = first pick, and so on.
  final int? alliancePick;
  final String? playoffLevel;
  final String? playoffStatus;
  final int? playoffWins;
  final int? playoffLosses;
  final int? playoffTies;
  final double? epa;
  final double? opr;
  final int scoutedMatches;
  final double? scoutedAveragePoints;
  final bool isCurrentEvent;

  const TeamSeasonEvent({
    required this.eventKey,
    this.name,
    this.startDate,
    this.endDate,
    this.week,
    this.type,
    this.status,
    this.qualRank,
    this.numTeams,
    this.qualWins,
    this.qualLosses,
    this.qualTies,
    this.rankingScore,
    this.allianceNumber,
    this.alliancePick,
    this.playoffLevel,
    this.playoffStatus,
    this.playoffWins,
    this.playoffLosses,
    this.playoffTies,
    this.epa,
    this.opr,
    this.scoutedMatches = 0,
    this.scoutedAveragePoints,
    this.isCurrentEvent = false,
  });

  factory TeamSeasonEvent.fromJson(Map<String, dynamic> json) => TeamSeasonEvent(
        eventKey: _s(json['eventKey']) ?? '',
        name: _s(json['name']),
        startDate: _s(json['startDate']),
        endDate: _s(json['endDate']),
        week: _i(json['week']),
        type: _s(json['type']),
        status: _s(json['status']),
        qualRank: _i(json['qualRank']),
        numTeams: _i(json['numTeams']),
        qualWins: _i(json['qualWins']),
        qualLosses: _i(json['qualLosses']),
        qualTies: _i(json['qualTies']),
        rankingScore: _d(json['rankingScore']),
        allianceNumber: _i(json['allianceNumber']),
        alliancePick: _i(json['alliancePick']),
        playoffLevel: _s(json['playoffLevel']),
        playoffStatus: _s(json['playoffStatus']),
        playoffWins: _i(json['playoffWins']),
        playoffLosses: _i(json['playoffLosses']),
        playoffTies: _i(json['playoffTies']),
        epa: _d(json['epa']),
        opr: _d(json['opr']),
        scoutedMatches: _i(json['scoutedMatches']) ?? 0,
        scoutedAveragePoints: _d(json['scoutedAveragePoints']),
        isCurrentEvent: json['isCurrentEvent'] == true,
      );
}

class TeamSeasonAward {
  final String name;
  final String? eventKey;

  const TeamSeasonAward({required this.name, this.eventKey});

  factory TeamSeasonAward.fromJson(Map<String, dynamic> json) =>
      TeamSeasonAward(name: _s(json['name']) ?? '', eventKey: _s(json['eventKey']));
}

class TeamSeasonSource {
  /// tba, first, statbotics, match13, ftcscout or scouting.
  final String id;

  /// ok, empty, skipped or error.
  final String status;

  /// For skipped: no_key, disabled or tba_used. For error: the failure message.
  final String? detail;

  const TeamSeasonSource({required this.id, required this.status, this.detail});

  factory TeamSeasonSource.fromJson(Map<String, dynamic> json) =>
      TeamSeasonSource(id: _s(json['id']) ?? '', status: _s(json['status']) ?? 'error', detail: _s(json['detail']));
}

class TeamSeasonResponse {
  final int teamNumber;
  final String program;
  final int year;
  final String? nickname;
  final int? rookieYear;
  final TeamSeasonSummary summary;
  final List<TeamSeasonRating> ratings;
  final List<TeamSeasonRank> ranks;
  final List<TeamSeasonEvent> events;
  final List<TeamSeasonAward> awards;
  final List<TeamSeasonSource> sources;
  final int generatedAt;

  const TeamSeasonResponse({
    required this.teamNumber,
    required this.program,
    required this.year,
    this.nickname,
    this.rookieYear,
    this.summary = const TeamSeasonSummary(),
    this.ratings = const [],
    this.ranks = const [],
    this.events = const [],
    this.awards = const [],
    this.sources = const [],
    this.generatedAt = 0,
  });

  factory TeamSeasonResponse.fromJson(Map<String, dynamic> json) => TeamSeasonResponse(
        teamNumber: _i(json['teamNumber']) ?? 0,
        program: _s(json['program']) ?? 'FRC',
        year: _i(json['year']) ?? DateTime.now().year,
        nickname: _s(json['nickname']),
        rookieYear: _i(json['rookieYear']),
        summary: json['summary'] is Map
            ? TeamSeasonSummary.fromJson(Map<String, dynamic>.from(json['summary'] as Map))
            : const TeamSeasonSummary(),
        ratings: _maps(json['ratings']).map(TeamSeasonRating.fromJson).toList(),
        ranks: _maps(json['ranks']).map(TeamSeasonRank.fromJson).toList(),
        events: _maps(json['events']).map(TeamSeasonEvent.fromJson).toList(),
        awards: _maps(json['awards']).map(TeamSeasonAward.fromJson).toList(),
        sources: _maps(json['sources']).map(TeamSeasonSource.fromJson).toList(),
        generatedAt: _i(json['generatedAt']) ?? 0,
      );

  bool get isFtc => program.toUpperCase() == 'FTC';
  bool get hasAnything => events.isNotEmpty || ratings.isNotEmpty || awards.isNotEmpty;

  TeamSeasonRating? rating(String source, String metric) {
    for (final r in ratings) {
      if (r.source == source && r.metric == metric) return r;
    }
    return null;
  }
}

// ─── Event readiness ─────────────────────────────────────────────────────────

class ReadinessCheck {
  final String id;

  /// ok, warn, fail or info.
  final String status;
  final Map<String, String> params;

  /// A website path that fixes the problem (/events, /assignments, ...).
  final String? link;

  const ReadinessCheck({required this.id, required this.status, this.params = const {}, this.link});

  factory ReadinessCheck.fromJson(Map<String, dynamic> json) {
    final raw = json['params'];
    return ReadinessCheck(
      id: _s(json['id']) ?? '',
      status: _s(json['status']) ?? 'info',
      params: raw is Map ? raw.map((k, v) => MapEntry(k.toString(), v?.toString() ?? '')) : const {},
      link: _s(json['link']),
    );
  }
}

class EventReadinessResponse {
  final String eventKey;
  final String? eventName;
  final String? startDate;
  final List<ReadinessCheck> checks;
  final int okCount;
  final int warnCount;
  final int failCount;
  final int generatedAt;

  const EventReadinessResponse({
    required this.eventKey,
    this.eventName,
    this.startDate,
    this.checks = const [],
    this.okCount = 0,
    this.warnCount = 0,
    this.failCount = 0,
    this.generatedAt = 0,
  });

  factory EventReadinessResponse.fromJson(Map<String, dynamic> json) => EventReadinessResponse(
        eventKey: _s(json['eventKey']) ?? '',
        eventName: _s(json['eventName']),
        startDate: _s(json['startDate']),
        checks: _maps(json['checks']).map(ReadinessCheck.fromJson).toList(),
        okCount: _i(json['okCount']) ?? 0,
        warnCount: _i(json['warnCount']) ?? 0,
        failCount: _i(json['failCount']) ?? 0,
        generatedAt: _i(json['generatedAt']) ?? 0,
      );
}
