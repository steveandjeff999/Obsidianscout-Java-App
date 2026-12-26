import 'dart:math' as math;

class ScoutingFieldModel {
  final String id;
  final String label;
  final String? description;
  final String
      type; // e.g. "counter", "number", "slider", "range", "toggle", "boolean", "select", "radio", "multiselect", "rating", "text", "textarea", "section", "checkbox"
  final bool required;
  final String? phase; // e.g. "auto", "teleop", "endgame"
  final String? placeholder;
  final dynamic defaultValue;
  final List<ScoutingOptionModel> options;
  final int? min;
  final int? max;
  final int? step;
  final int? doubleStep;
  final double? pointsPer;
  /// Timer fields only: "stopwatch" (total seconds) or "cycle" (average seconds per lap).
  final String? mode;
  /// Any unmodeled JSON keys preserved across round-trips.
  final Map<String, dynamic> extra;

  ScoutingFieldModel({
    required this.id,
    required this.label,
    this.description,
    required this.type,
    this.required = false,
    this.phase,
    this.placeholder,
    this.defaultValue,
    this.options = const [],
    this.min,
    this.max,
    this.step,
    this.doubleStep,
    this.pointsPer,
    this.mode,
    this.extra = const {},
  });

  ScoutingFieldModel copyWith({
    String? id,
    String? label,
    String? description,
    String? type,
    bool? required,
    String? phase,
    String? placeholder,
    dynamic defaultValue,
    List<ScoutingOptionModel>? options,
    int? min,
    int? max,
    int? step,
    int? doubleStep,
    double? pointsPer,
    String? mode,
    Map<String, dynamic>? extra,
    bool clearMin = false,
    bool clearMax = false,
    bool clearStep = false,
    bool clearDoubleStep = false,
    bool clearPointsPer = false,
    bool clearPhase = false,
  }) {
    return ScoutingFieldModel(
      id: id ?? this.id,
      label: label ?? this.label,
      description: description ?? this.description,
      type: type ?? this.type,
      required: required ?? this.required,
      phase: clearPhase ? null : (phase ?? this.phase),
      placeholder: placeholder ?? this.placeholder,
      defaultValue: defaultValue ?? this.defaultValue,
      options: options ?? this.options,
      min: clearMin ? null : (min ?? this.min),
      max: clearMax ? null : (max ?? this.max),
      step: clearStep ? null : (step ?? this.step),
      doubleStep: clearDoubleStep ? null : (doubleStep ?? this.doubleStep),
      pointsPer: clearPointsPer ? null : (pointsPer ?? this.pointsPer),
      mode: mode ?? this.mode,
      extra: extra ?? this.extra,
    );
  }

  factory ScoutingFieldModel.fromJson(Map<String, dynamic> json) {
    // Parse label which may be a raw String or localized JsonObject e.g. {"en": "Label"}
    String parsedLabel = "";
    if (json['label'] is Map) {
      parsedLabel =
          (json['label'] as Map)['en']?.toString() ?? json['id'] ?? '';
    } else {
      parsedLabel = json['label']?.toString() ??
          json['name']?.toString() ??
          json['title']?.toString() ??
          json['id'] ??
          '';
    }

    String? parsedDesc;
    if (json['description'] is Map) {
      parsedDesc = (json['description'] as Map)['en']?.toString();
    } else {
      parsedDesc = json['description']?.toString() ??
          json['helpText']?.toString() ??
          json['subtitle']?.toString();
    }

    List<ScoutingOptionModel> parsedOptions = [];
    if (json['options'] is List) {
      parsedOptions = (json['options'] as List).map((opt) {
        if (opt is Map<String, dynamic>) {
          return ScoutingOptionModel.fromJson(opt);
        } else if (opt is Map) {
          return ScoutingOptionModel.fromJson(Map<String, dynamic>.from(opt));
        } else {
          return ScoutingOptionModel(
              label: opt.toString(), value: opt.toString());
        }
      }).toList();
    }

    const knownKeys = {
      'id', 'key', 'label', 'name', 'title', 'description', 'helpText',
      'subtitle', 'type', 'fieldType', 'required', 'phase', 'placeholder',
      'hint', 'defaultValue', 'default', 'options', 'min', 'max', 'step',
      'doubleStep', 'double_step', 'pointsPer', 'points_per', 'mode',
    };
    final extra = <String, dynamic>{};
    for (final entry in json.entries) {
      if (!knownKeys.contains(entry.key)) {
        extra[entry.key] = entry.value;
      }
    }

    final parsedType =
        json['type']?.toString() ?? json['fieldType']?.toString() ?? 'text';
    return ScoutingFieldModel(
      id: json['id']?.toString() ?? json['key']?.toString() ?? '',
      label: parsedLabel,
      description: parsedDesc,
      type: parsedType,
      required: parsedType == 'text' ? false : (json['required'] == true),
      phase: json['phase']?.toString(),
      placeholder: json['placeholder']?.toString() ?? json['hint']?.toString(),
      defaultValue: json['defaultValue'] ?? json['default'],
      options: parsedOptions,
      min: (json['min'] as num?)?.toInt(),
      max: (json['max'] as num?)?.toInt(),
      step: (json['step'] as num?)?.toInt(),
      doubleStep: (json['doubleStep'] as num?)?.toInt() ??
          (json['double_step'] as num?)?.toInt(),
      pointsPer: (json['pointsPer'] as num?)?.toDouble() ??
          (json['points_per'] as num?)?.toDouble(),
      mode: json['mode']?.toString(),
      extra: extra,
    );
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = {
      ...extra,
      'id': id,
      'label': label,
      'type': type,
    };

    if (phase != null && phase!.isNotEmpty) {
      data['phase'] =
          (phase!.toLowerCase() == 'general' || phase!.trim().isEmpty)
              ? 'teleop'
              : phase;
    }

    if (type != 'section') {
      if (description != null && description!.isNotEmpty) {
        data['description'] = description;
      }
      if (type != 'text' && required) {
        data['required'] = true;
      }
      if (placeholder != null && placeholder!.isNotEmpty) {
        data['placeholder'] = placeholder;
      }
      if (defaultValue != null) {
        data['defaultValue'] = defaultValue;
      }

      if (type == 'select' || type == 'radio' || type == 'multiselect') {
        data['options'] = options.map((o) => o.toJson()).toList();
      }

      if (min != null) data['min'] = min;
      if (max != null) data['max'] = max;
      if (step != null) data['step'] = step;
      if (type == 'counter' && doubleStep != null) {
        data['doubleStep'] = doubleStep;
      }
      if (pointsPer != null) {
        data['pointsPer'] = pointsPer;
      }
      if (type == 'timer' && mode != null && mode!.isNotEmpty) {
        data['mode'] = mode;
      }
    }

    return data;
  }
}

class ScoutingOptionModel {
  final String label;
  final String value;
  final double points;

  ScoutingOptionModel({
    required this.label,
    required this.value,
    this.points = 0.0,
  });

  ScoutingOptionModel copyWith({
    String? label,
    String? value,
    double? points,
  }) {
    return ScoutingOptionModel(
      label: label ?? this.label,
      value: value ?? this.value,
      points: points ?? this.points,
    );
  }

  factory ScoutingOptionModel.fromJson(Map<String, dynamic> json) {
    String parsedLabel = "";
    if (json['label'] is Map) {
      parsedLabel = (json['label'] as Map)['en']?.toString() ??
          json['value']?.toString() ??
          '';
    } else {
      parsedLabel =
          json['label']?.toString() ?? json['value']?.toString() ?? '';
    }

    return ScoutingOptionModel(
      label: parsedLabel,
      value: json['value']?.toString() ?? '',
      points: (json['points'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'label': label,
      'value': value,
      'points': points,
    };
  }
}

class ScoutingConfigModel {
  final int version;
  final String title;
  final List<ScoutingFieldModel> fields;
  final List<AnalyticsWidgetModel> analytics;
  final bool enableRobotRoleCollection;
  final String? tbaKey;
  final String? firstUsername;
  final String? firstKey;
  final String? eventCode;

  /// Canvas layout for the match form, designed on the website. The app shows the classic form but must keep this
  /// as-is so saving the config from the app doesn't wipe the team's canvas (or its choice of the classic list).
  final Map<String, dynamic>? layout;
  /// Any unmodeled top-level JSON keys preserved across round-trips.
  final Map<String, dynamic> extra;

  ScoutingConfigModel({
    this.version = 1,
    this.title = 'ObsidianScout',
    this.fields = const [],
    this.analytics = const [],
    this.enableRobotRoleCollection = false,
    this.tbaKey,
    this.firstUsername,
    this.firstKey,
    this.eventCode,
    this.layout,
    this.extra = const {},
  });

  ScoutingConfigModel copyWith({
    int? version,
    String? title,
    List<ScoutingFieldModel>? fields,
    List<AnalyticsWidgetModel>? analytics,
    bool? enableRobotRoleCollection,
    String? tbaKey,
    String? firstUsername,
    String? firstKey,
    String? eventCode,
    Map<String, dynamic>? layout,
    Map<String, dynamic>? extra,
    /// Removes the layout (so the season's default canvas applies again).
    bool clearLayout = false,
  }) {
    return ScoutingConfigModel(
      version: version ?? this.version,
      title: title ?? this.title,
      fields: fields ?? this.fields,
      analytics: analytics ?? this.analytics,
      enableRobotRoleCollection:
          enableRobotRoleCollection ?? this.enableRobotRoleCollection,
      tbaKey: tbaKey ?? this.tbaKey,
      firstUsername: firstUsername ?? this.firstUsername,
      firstKey: firstKey ?? this.firstKey,
      eventCode: eventCode ?? this.eventCode,
      layout: clearLayout ? null : (layout ?? this.layout),
      extra: extra ?? this.extra,
    );
  }

  factory ScoutingConfigModel.fromJson(Map<String, dynamic> json) {
    List<ScoutingFieldModel> parsedFields = [];
    if (json['fields'] is List) {
      parsedFields = (json['fields'] as List)
          .whereType<Map>()
          .map((f) => ScoutingFieldModel.fromJson(Map<String, dynamic>.from(f)))
          .toList();
    }

    List<AnalyticsWidgetModel> parsedAnalytics = [];
    if (json['analytics'] is List) {
      parsedAnalytics = (json['analytics'] as List)
          .whereType<Map>()
          .map((a) => AnalyticsWidgetModel.fromJson(Map<String, dynamic>.from(a)))
          .toList();
    }

    const knownKeys = {
      'version', 'title', 'fields', 'analytics', 'enable_robot_role_collection',
      'enableRobotRoleCollection', 'tba_key', 'first_username', 'first_key',
      'event_code', 'layout',
    };
    final extra = <String, dynamic>{};
    for (final entry in json.entries) {
      if (!knownKeys.contains(entry.key)) {
        extra[entry.key] = entry.value;
      }
    }

    return ScoutingConfigModel(
      version: (json['version'] as num?)?.toInt() ?? 1,
      title: json['title']?.toString() ?? 'ObsidianScout',
      fields: parsedFields,
      analytics: parsedAnalytics,
      enableRobotRoleCollection: json['enable_robot_role_collection'] == true ||
          json['enableRobotRoleCollection'] == true,
      tbaKey: json['tba_key']?.toString(),
      firstUsername: json['first_username']?.toString(),
      firstKey: json['first_key']?.toString(),
      eventCode: json['event_code']?.toString(),
      layout: json['layout'] is Map ? Map<String, dynamic>.from(json['layout'] as Map) : null,
      extra: extra,
    );
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = {
      ...extra,
      'version': version,
      'title': title,
      'fields': fields.map((f) => f.toJson()).toList(),
    };

    if (analytics.isNotEmpty) {
      data['analytics'] = analytics.map((a) => a.toJson()).toList();
    }

    if (enableRobotRoleCollection) {
      data['enable_robot_role_collection'] = true;
      data['enableRobotRoleCollection'] = true;
    }

    if (tbaKey != null) data['tba_key'] = tbaKey;
    if (firstUsername != null) data['first_username'] = firstUsername;
    if (firstKey != null) data['first_key'] = firstKey;
    if (eventCode != null) data['event_code'] = eventCode;
    if (layout != null) data['layout'] = layout;

    return data;
  }
}

class DefaultConfigPresetModel {
  final String? id;
  final String name;
  final String program;
  final String configType;
  final String configJson;
  final bool isDefault;
  final String? updatedAt;

  DefaultConfigPresetModel({
    this.id,
    required this.name,
    required this.program,
    required this.configType,
    required this.configJson,
    this.isDefault = false,
    this.updatedAt,
  });

  factory DefaultConfigPresetModel.fromJson(Map<String, dynamic> json) {
    return DefaultConfigPresetModel(
      id: json['id']?.toString(),
      name: json['name']?.toString() ?? '',
      program: json['program']?.toString() ?? 'FRC',
      configType: json['configType']?.toString() ??
          json['config_type']?.toString() ??
          'match',
      configJson: json['configJson']?.toString() ??
          json['config_json']?.toString() ??
          '{}',
      isDefault: json['isDefault'] == true || json['is_default'] == true,
      updatedAt:
          json['updatedAt']?.toString() ?? json['updated_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'program': program,
      'configType': configType,
      'configJson': configJson,
      'isDefault': isDefault,
      if (updatedAt != null) 'updatedAt': updatedAt,
    };
  }
}

class AnalyticsWidgetModel {
  final String id;
  final String title;
  final String type; // "count", "avg", "sum", "bar", "score_total", "score_avg"
  final String? fieldId;
  final double? value;
  final List<AnalyticsSeriesPointModel> series;
  final Map<String, dynamic> extra;

  AnalyticsWidgetModel({
    required this.id,
    required this.title,
    required this.type,
    this.fieldId,
    this.value,
    this.series = const [],
    this.extra = const {},
  });

  factory AnalyticsWidgetModel.fromJson(Map<String, dynamic> json) {
    List<AnalyticsSeriesPointModel> parsedSeries = [];
    if (json['series'] is List) {
      parsedSeries = (json['series'] as List)
          .whereType<Map>()
          .map((s) =>
              AnalyticsSeriesPointModel.fromJson(Map<String, dynamic>.from(s)))
          .toList();
    }

    const knownKeys = {'id', 'title', 'type', 'fieldId', 'value', 'series'};
    final extra = <String, dynamic>{};
    for (final entry in json.entries) {
      if (!knownKeys.contains(entry.key)) {
        extra[entry.key] = entry.value;
      }
    }

    return AnalyticsWidgetModel(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      type: json['type']?.toString() ?? 'metric',
      fieldId: json['fieldId']?.toString(),
      value: (json['value'] as num?)?.toDouble(),
      series: parsedSeries,
      extra: extra,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      ...extra,
      'id': id,
      'title': title,
      'type': type,
      if (fieldId != null) 'fieldId': fieldId,
    };
  }
}

class AnalyticsSeriesPointModel {
  final String label;
  final double value;

  AnalyticsSeriesPointModel({
    required this.label,
    required this.value,
  });

  factory AnalyticsSeriesPointModel.fromJson(Map<String, dynamic> json) {
    return AnalyticsSeriesPointModel(
      label: json['label']?.toString() ?? '',
      value: (json['value'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Pages every CUSTOM-role user has, whatever an admin picked (matches the server's CUSTOM_ROLE_BASE_PAGES).
const List<String> customRoleBasePages = ['dashboard', 'my-assignments'];

/// Team admin pages a CUSTOM user can be given (matches the server's CUSTOM_ROLE_ADMIN_PAGES).
const List<String> customRoleAdminPages = [
  'assignments',
  'admin-settings',
  'users',
  'scouter-report',
  'banners'
];

/// Pages an admin can give a CUSTOM user, with labels. Superadmin pages are never offered (matches the server).
const List<MapEntry<String, String>> customRoleGrantablePages = [
  MapEntry('scout', 'Scout'),
  MapEntry('pit-scout', 'Pit Scout'),
  MapEntry('qual-scout', 'Qual Scout'),
  MapEntry('prescout', 'Pre-Scout'),
  MapEntry('qr-scanner', 'QR Scanner'),
  MapEntry('scout-history', 'Scout History'),
  MapEntry('all-data', 'All Data'),
  MapEntry('match-data', 'Match Data'),
  MapEntry('qual-data', 'Qual Data'),
  MapEntry('pit-data', 'Pit Data'),
  MapEntry('analytics', 'Analytics'),
  MapEntry('custom-analytics', 'Custom Analytics'),
  MapEntry('data-validation', 'Data Validation'),
  MapEntry('graphs', 'Graphs'),
  MapEntry('events', 'Events'),
  MapEntry('teams', 'Teams'),
  MapEntry('rankings', 'Rankings'),
  MapEntry('projected-rankings', 'Projected Rankings'),
  MapEntry('qual-rankings', 'Qual Rankings'),
  MapEntry('matches', 'Matches'),
  MapEntry('predictor', 'Predictor'),
  MapEntry('event-predictor', 'Event Predictor'),
  MapEntry('alliances', 'Alliances'),
  MapEntry('alliance-selection', 'Alliance Selection'),
  MapEntry('playoff-bracket', 'Playoff Bracket'),
  MapEntry('pick-list', 'Pick List'),
  MapEntry('match-briefing', 'Match Briefing'),
  MapEntry('match-planning', 'Match Planning'),
  MapEntry('chat', 'Chat'),
  MapEntry('backup', 'Data Sharing'),
  MapEntry('docs', 'Docs'),
  MapEntry('contact', 'Contact'),
  MapEntry('assignments', 'Scouting Assignments (Admin)'),
  MapEntry('admin-settings', 'Admin Settings'),
  MapEntry('users', 'Users'),
  MapEntry('scouter-report', 'Scout Report'),
  MapEntry('banners', 'Banners'),
];

const List<String> defaultScoutPages = [
  'dashboard',
  'event-info',
  'chat',
  'scout',
  'pit-scout',
  'qual-scout',
  'qr-scanner',
  'contact',
  'scout-history',
];

const List<String> defaultAnalyticsPages = [
  'dashboard',
  'event-info',
  'events',
  'scout',
  'pit-scout',
  'qual-scout',
  'qr-scanner',
  'all-data',
  'match-data',
  'qual-data',
  'pit-data',
  'analytics',
  'custom-analytics',
  'graphs',
  'data-validation',
  'teams',
  'rankings',
  'qual-rankings',
  'matches',
  'predictor',
  'event-predictor',
  'alliances',
  'alliance-selection',
  'playoff-bracket',
  'pick-list',
  'match-briefing',
  'match-planning',
  'chat',
  'backup',
  'docs',
  'contact',
  'scout-history',
];

const List<String> defaultAdminPages = [
  'dashboard',
  'event-info',
  'admin-settings',
  'default-configs',
  'config-editor',
  'users',
  'banners',
  'scout',
  'pit-scout',
  'qual-scout',
  'qr-scanner',
  'all-data',
  'match-data',
  'qual-data',
  'pit-data',
  'analytics',
  'custom-analytics',
  'graphs',
  'data-validation',
  'events',
  'teams',
  'rankings',
  'qual-rankings',
  'matches',
  'predictor',
  'event-predictor',
  'alliances',
  'alliance-selection',
  'playoff-bracket',
  'pick-list',
  'match-briefing',
  'match-planning',
  'chat',
  'backup',
  'docs',
  'contact',
  'scout-history',
];

const List<String> superAdminOnlyPages = [
  'cluster-management',
  'error-reports',
  'load-profiler',
  'server-insights',
  'fcm-settings',
  'migration',
  'redis-status',
  'backup',
  'logs',
];

const List<String> adminOnlyBasePages = [
  'users',
  'banners',
  'admin-settings',
  'default-configs',
  'config-editor',
];

const List<String> bypassPages = [
  'settings',
  'login',
  'index',
  'dashboard',
  'theme-editor',
  'team',
  'reset-password',
  'config-migration',
  'schema-history',
  'tutorials',
  'assistant',
  'public-data',
  'my-stats',
  'agent-review',
  'automations',
  'assistant-features',
];

class UserModel {
  final String id;
  final String username;
  final int teamNumber;
  final String program;
  final String role; // "SUPERADMIN", "ADMIN", "ANALYTICS", "CUSTOM", "SCOUT"
  final String? email;
  final String? profilePicture;
  final String? notificationPreference;

  /// Personal Settings > Non-Scouting Tools: shows drive-team tools such as the Match Checklist.
  final bool nonScoutingToolsEnabled;

  /// Personal Settings > AI Assistant: the user's opt-in, shared with the website.
  final bool localAiEnabled;
  final String? createdAt;
  final String? lastLogin;

  /// For a CUSTOM user, the pages an admin picked (sent on the admin users list); empty otherwise.
  final List<String> customPages;

  UserModel({
    required this.id,
    required this.username,
    required this.teamNumber,
    this.program = 'FRC',
    this.role = 'SCOUT',
    this.email,
    this.profilePicture,
    this.notificationPreference,
    this.nonScoutingToolsEnabled = false,
    this.localAiEnabled = false,
    this.createdAt,
    this.lastLogin,
    this.customPages = const [],
  });

  String get displayName => username;

  bool get isCustom => role.toUpperCase() == 'CUSTOM';

  bool get isSuperAdmin => role.toUpperCase() == 'SUPERADMIN';
  bool get isAdmin => isSuperAdmin || role.toUpperCase() == 'ADMIN';
  bool get canAccessAnalytics => isAdmin || role.toUpperCase() == 'ANALYTICS';

  bool canEdit(UserModel targetUser) {
    if (isSuperAdmin) return true;
    if (isAdmin) {
      // The server treats FRC and FTC teams with the same number as different teams.
      return !targetUser.isSuperAdmin &&
          targetUser.teamNumber == teamNumber &&
          targetUser.program.toUpperCase() == program.toUpperCase();
    }
    return false;
  }

  bool canChangeUsername(UserModel targetUser) {
    if (isSuperAdmin) return true;
    return false;
  }

  bool canChangeRole(UserModel targetUser) {
    if (isSuperAdmin) return true;
    if (isAdmin) {
      return !targetUser.isSuperAdmin;
    }
    return false;
  }

  String get roleDisplayLabel {
    final r = role.toUpperCase();
    if (r == 'SUPERADMIN') return 'Site Admin';
    if (r.isEmpty) return 'Scout';
    return r[0] + r.substring(1).toLowerCase();
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    String roleVal = 'SCOUT';
    if (json['role'] != null && json['role'].toString().trim().isNotEmpty) {
      roleVal = json['role'].toString().toUpperCase();
    } else if (json['roles'] is List && (json['roles'] as List).isNotEmpty) {
      roleVal = (json['roles'] as List).first.toString().toUpperCase();
    }
    return UserModel(
      id: json['id']?.toString() ?? json['userId']?.toString() ?? '',
      username: json['username']?.toString() ?? json['name']?.toString() ?? '',
      teamNumber: (json['teamNumber'] as num?)?.toInt() ?? 0,
      program: json['program']?.toString() ?? 'FRC',
      role: roleVal,
      email: json['email']?.toString(),
      profilePicture: json['profilePicture']?.toString(),
      notificationPreference: json['notificationPreference']?.toString(),
      nonScoutingToolsEnabled: json['nonScoutingToolsEnabled'] == true,
      localAiEnabled: json['localAiEnabled'] == true,
      createdAt: json['createdAt']?.toString(),
      lastLogin: json['lastLogin']?.toString(),
      customPages: json['customPages'] is List
          ? (json['customPages'] as List).map((e) => e.toString()).toList()
          : const [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'teamNumber': teamNumber,
      'program': program,
      'role': role,
      'email': email,
      'profilePicture': profilePicture,
      'notificationPreference': notificationPreference,
      'nonScoutingToolsEnabled': nonScoutingToolsEnabled,
      'localAiEnabled': localAiEnabled,
      'createdAt': createdAt,
      'lastLogin': lastLogin,
      if (customPages.isNotEmpty) 'customPages': customPages,
    };
  }
}

class ApiKeysModel {
  final String tbaKey;
  final String firstUsername;
  final String firstKey;
  final String match13Key;

  ApiKeysModel({
    this.tbaKey = '',
    this.firstUsername = '',
    this.firstKey = '',
    this.match13Key = '',
  });

  factory ApiKeysModel.fromJson(Map<String, dynamic> json) {
    return ApiKeysModel(
      tbaKey: json['tbaKey']?.toString() ?? json['tba_key']?.toString() ?? '',
      firstUsername: json['firstUsername']?.toString() ??
          json['first_username']?.toString() ??
          '',
      firstKey:
          json['firstKey']?.toString() ?? json['first_key']?.toString() ?? '',
      match13Key: json['match13Key']?.toString() ??
          json['match13_key']?.toString() ??
          json['match13ApiKey']?.toString() ??
          '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'tbaKey': tbaKey,
      'firstUsername': firstUsername,
      'firstKey': firstKey,
      'match13Key': match13Key,
    };
  }

  ApiKeysModel copyWith({
    String? tbaKey,
    String? firstUsername,
    String? firstKey,
    String? match13Key,
  }) {
    return ApiKeysModel(
      tbaKey: tbaKey ?? this.tbaKey,
      firstUsername: firstUsername ?? this.firstUsername,
      firstKey: firstKey ?? this.firstKey,
      match13Key: match13Key ?? this.match13Key,
    );
  }
}

class ThemePresetModel {
  final String name;
  final String lightAccent;
  final String lightAccent2;
  final String lightAccent3;
  final String lightBg;
  final String lightInk;
  final String lightMuted;
  final String darkAccent;
  final String darkAccent2;
  final String darkAccent3;
  final String darkBg;
  final String darkInk;
  final String darkMuted;
  final String lightRadius;
  final String darkRadius;
  final String btnRadius;
  final String lightCard;
  final String darkCard;

  const ThemePresetModel({
    this.name = 'Default',
    this.lightAccent = '#0b8f88',
    this.lightAccent2 = '#f28b35',
    this.lightAccent3 = '#255a9c',
    this.lightBg = '#ffffff',
    this.lightInk = '#1d1a17',
    this.lightMuted = '#5f5b55',
    this.lightRadius = '999px',
    this.darkAccent = '#3ccfc0',
    this.darkAccent2 = '#f2a353',
    this.darkAccent3 = '#6aa2ff',
    this.darkBg = '#09090b',
    this.darkInk = '#f4f2ed',
    this.darkMuted = '#c3bfb8',
    this.darkRadius = '999px',
    this.btnRadius = '999px',
    this.lightCard = '',
    this.darkCard = '',
  });

  /// Every field left at its default, as the website saves an untouched theme.
  const ThemePresetModel.blank({this.name = 'Default'})
      : lightAccent = '',
        lightAccent2 = '',
        lightAccent3 = '',
        lightBg = '',
        lightInk = '',
        lightMuted = '',
        lightRadius = '',
        darkAccent = '',
        darkAccent2 = '',
        darkAccent3 = '',
        darkBg = '',
        darkInk = '',
        darkMuted = '',
        darkRadius = '',
        btnRadius = '',
        lightCard = '',
        darkCard = '';

  /// The "Default" preset used to be saved with the old palette written out in full; those values mean "default".
  /// Themes saved since then leave [btnRadius] blank, so every colour in them is deliberate. Same rule as the
  /// website's js/layout/theme.js.
  bool get hasLegacyDefaults => (name.isEmpty || name == 'Default') && btnRadius.isNotEmpty;

  factory ThemePresetModel.fromJson(Map<String, dynamic> json) {
    return ThemePresetModel(
      name: json['name']?.toString() ?? 'Default',
      lightAccent: json['lightAccent']?.toString() ?? '#0b8f88',
      lightAccent2: json['lightAccent2']?.toString() ?? '#f28b35',
      lightAccent3: json['lightAccent3']?.toString() ?? '#255a9c',
      lightBg: json['lightBg']?.toString() ?? '#ffffff',
      lightInk: json['lightInk']?.toString() ?? '#1d1a17',
      lightMuted: json['lightMuted']?.toString() ?? '#5f5b55',
      lightRadius: json['lightRadius']?.toString() ??
          json['btnRadius']?.toString() ??
          '999px',
      darkAccent: json['darkAccent']?.toString() ?? '#3ccfc0',
      darkAccent2: json['darkAccent2']?.toString() ?? '#f2a353',
      darkAccent3: json['darkAccent3']?.toString() ?? '#6aa2ff',
      darkBg: json['darkBg']?.toString() ?? '#09090b',
      darkInk: json['darkInk']?.toString() ?? '#f4f2ed',
      darkMuted: json['darkMuted']?.toString() ?? '#c3bfb8',
      darkRadius: json['darkRadius']?.toString() ??
          json['btnRadius']?.toString() ??
          '999px',
      btnRadius: json['btnRadius']?.toString() ?? '999px',
      lightCard: json['lightCard']?.toString() ?? '',
      darkCard: json['darkCard']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'lightAccent': lightAccent,
      'lightAccent2': lightAccent2,
      'lightAccent3': lightAccent3,
      'lightBg': lightBg,
      'lightInk': lightInk,
      'lightMuted': lightMuted,
      'lightRadius': lightRadius,
      'darkAccent': darkAccent,
      'darkAccent2': darkAccent2,
      'darkAccent3': darkAccent3,
      'darkBg': darkBg,
      'darkInk': darkInk,
      'darkMuted': darkMuted,
      'darkRadius': darkRadius,
      // Sent as stored: blank marks a theme whose defaults are saved as '' (see [hasLegacyDefaults]).
      'btnRadius': btnRadius,
      'lightCard': lightCard,
      'darkCard': darkCard,
    };
  }

  ThemePresetModel copyWith({
    String? name,
    String? lightAccent,
    String? lightAccent2,
    String? lightAccent3,
    String? lightBg,
    String? lightInk,
    String? lightMuted,
    String? lightRadius,
    String? darkAccent,
    String? darkAccent2,
    String? darkAccent3,
    String? darkBg,
    String? darkInk,
    String? darkMuted,
    String? darkRadius,
    String? btnRadius,
    String? lightCard,
    String? darkCard,
  }) {
    return ThemePresetModel(
      name: name ?? this.name,
      lightAccent: lightAccent ?? this.lightAccent,
      lightAccent2: lightAccent2 ?? this.lightAccent2,
      lightAccent3: lightAccent3 ?? this.lightAccent3,
      lightBg: lightBg ?? this.lightBg,
      lightInk: lightInk ?? this.lightInk,
      lightMuted: lightMuted ?? this.lightMuted,
      lightRadius: lightRadius ?? this.lightRadius,
      darkAccent: darkAccent ?? this.darkAccent,
      darkAccent2: darkAccent2 ?? this.darkAccent2,
      darkAccent3: darkAccent3 ?? this.darkAccent3,
      darkBg: darkBg ?? this.darkBg,
      darkInk: darkInk ?? this.darkInk,
      darkMuted: darkMuted ?? this.darkMuted,
      darkRadius: darkRadius ?? this.darkRadius,
      btnRadius: btnRadius ?? this.btnRadius,
      lightCard: lightCard ?? this.lightCard,
      darkCard: darkCard ?? this.darkCard,
    );
  }
}

/// Mirrors the server's RecencyBiasSettings: weights recent scouted matches more heavily.
class RecencyBiasSettingsModel {
  static const String modeExponential = 'exponential';
  static const String modeLastN = 'lastN';

  final bool enabled;
  final String mode;
  final double halfLifeMatches;
  final int windowSize;
  final int minMatches;
  final double prescoutWeight;

  const RecencyBiasSettingsModel({
    this.enabled = false,
    this.mode = modeExponential,
    this.halfLifeMatches = 4.0,
    this.windowSize = 6,
    this.minMatches = 4,
    this.prescoutWeight = 0.5,
  });

  factory RecencyBiasSettingsModel.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic v, double fallback) =>
        v is num ? v.toDouble() : double.tryParse('$v') ?? fallback;
    int toInt(dynamic v, int fallback) =>
        v is num ? v.toInt() : int.tryParse('$v') ?? fallback;
    return RecencyBiasSettingsModel(
      enabled: json['enabled'] == true,
      mode: json['mode'] == modeLastN ? modeLastN : modeExponential,
      halfLifeMatches: toDouble(json['halfLifeMatches'], 4.0),
      windowSize: toInt(json['windowSize'], 6),
      minMatches: toInt(json['minMatches'], 4),
      prescoutWeight: toDouble(json['prescoutWeight'], 0.5),
    ).normalized();
  }

  /// Same limits the server enforces.
  RecencyBiasSettingsModel normalized() => RecencyBiasSettingsModel(
        enabled: enabled,
        mode: mode == modeLastN ? modeLastN : modeExponential,
        halfLifeMatches: halfLifeMatches.isFinite
            ? halfLifeMatches.clamp(1.0, 20.0).toDouble()
            : 4.0,
        windowSize: windowSize.clamp(1, 30).toInt(),
        minMatches: minMatches.clamp(1, 15).toInt(),
        prescoutWeight: prescoutWeight.isFinite
            ? prescoutWeight.clamp(0.0, 1.0).toDouble()
            : 0.5,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'mode': mode,
        'halfLifeMatches': halfLifeMatches,
        'windowSize': windowSize,
        'minMatches': minMatches,
        'prescoutWeight': prescoutWeight,
      };

  RecencyBiasSettingsModel copyWith({
    bool? enabled,
    String? mode,
    double? halfLifeMatches,
    int? windowSize,
    int? minMatches,
    double? prescoutWeight,
  }) {
    return RecencyBiasSettingsModel(
      enabled: enabled ?? this.enabled,
      mode: mode ?? this.mode,
      halfLifeMatches: halfLifeMatches ?? this.halfLifeMatches,
      windowSize: windowSize ?? this.windowSize,
      minMatches: minMatches ?? this.minMatches,
      prescoutWeight: prescoutWeight ?? this.prescoutWeight,
    );
  }

  /// Weight of the match [age] matches back from the newest (newest = 0).
  double weightForAge(int age) {
    if (mode == modeLastN) return age < windowSize ? 1.0 : 0.0;
    return math.pow(0.5, age / halfLifeMatches).toDouble();
  }
}

/// One event in the settings "Don't know your event code?" picker.
class EventCatalogEntryModel {
  /// The event code to use (TBA's for FRC, FTC Scout's for FTC).
  final String code;

  /// FIRST's code when it differs from [code]; empty otherwise.
  final String altCode;
  final String name;
  final String? startDate;
  final String? endDate;
  final String location;
  final int? week;
  final String type;

  EventCatalogEntryModel({
    required this.code,
    this.altCode = '',
    required this.name,
    this.startDate,
    this.endDate,
    this.location = '',
    this.week,
    this.type = '',
  });

  factory EventCatalogEntryModel.fromJson(Map<String, dynamic> json) =>
      EventCatalogEntryModel(
        code: json['code']?.toString() ?? '',
        altCode: json['altCode']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        startDate: json['startDate']?.toString(),
        endDate: json['endDate']?.toString(),
        location: json['location']?.toString() ?? '',
        week: (json['week'] as num?)?.toInt(),
        type: json['type']?.toString() ?? '',
      );

  late final String searchText = [name, code, altCode, location, type, if (week != null) 'week $week']
      .join(' ')
      .toLowerCase();
}

class EventCatalogModel {
  final int year;

  /// False when the server can't list events (FRC with no TBA or FIRST key anywhere).
  final bool available;
  final DateTime? fetchedAt;
  final List<EventCatalogEntryModel> events;

  const EventCatalogModel({
    required this.year,
    required this.available,
    this.fetchedAt,
    this.events = const [],
  });

  factory EventCatalogModel.fromJson(Map<String, dynamic> json) => EventCatalogModel(
        year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
        available: json['available'] != false,
        fetchedAt: DateTime.tryParse(json['fetchedAt']?.toString() ?? ''),
        events: (json['events'] is List)
            ? (json['events'] as List)
                .whereType<Map<String, dynamic>>()
                .map(EventCatalogEntryModel.fromJson)
                .toList()
            : const [],
      );
}

class AppSettingsModel {
  final int year;
  final String eventCode;

  /// FIRST's code for the event when it differs from [eventCode] (TBA "arc", FIRST "ARCHIMEDES"). Null when
  /// the server didn't report it; omitted on save so the server keeps its value.
  final String? alternateEventCode;
  final String eventKey;
  final String timezone;
  final bool chatEnabled;

  /// Match predictions game (scouts pick each match's winner). Null when the server didn't report it;
  /// omitted on save so the server keeps its value.
  final bool? matchPredictionsEnabled;

  /// Scouts see their own accuracy on My Stats (#14). Null when the server didn't report it; omitted on save.
  final bool? scoutsSeeOwnAccuracy;

  /// Scouts' devices report battery and storage to admins (#76). Null when the server didn't report it; omitted on save.
  final bool? showScoutDeviceStatus;

  /// Anyone can browse and analyze the team's data on the web Public Data page. Null when the server
  /// didn't report it; omitted on save so the server keeps its value.
  final bool? dataPublic;

  /// With [dataPublic], notes and comments are shown instead of redacted. Same null handling.
  final bool? dataPublicIncludeNotes;
  final bool registrationLocked;

  /// Roles allowed on the create-account page (null = not reported by the server; keep its value).
  final List<String>? selfRegisterRoles;
  final bool useStatboticsEpa;
  final bool useMatch13xP;
  final bool useTbaOpr;

  /// Null when the server didn't report it; omitted on save so the server keeps its value.
  final RecencyBiasSettingsModel? recencyBias;
  final List<String> scoutPages;
  final List<String> analyticsPages;
  final List<String> adminPages;

  /// Sent only to a CUSTOM user: the pages an admin picked for them. Null for every other role.
  final List<String>? customPages;
  final String program;
  final String serverVersion;
  final ApiKeysModel apiKeys;
  final String statboticsBaseUrl;
  final String match13BaseUrl;
  final ThemePresetModel? theme;
  final List<ThemePresetModel> themes;
  final String activeThemeName;

  AppSettingsModel({
    this.year = 2026,
    this.eventCode = '',
    this.alternateEventCode,
    this.eventKey = '',
    this.timezone = 'America/New_York',
    this.chatEnabled = true,
    this.matchPredictionsEnabled,
    this.scoutsSeeOwnAccuracy,
    this.showScoutDeviceStatus,
    this.dataPublic,
    this.dataPublicIncludeNotes,
    this.registrationLocked = false,
    this.selfRegisterRoles,
    this.useStatboticsEpa = false,
    this.useMatch13xP = false,
    this.useTbaOpr = false,
    this.recencyBias,
    this.scoutPages = defaultScoutPages,
    this.analyticsPages = defaultAnalyticsPages,
    this.adminPages = defaultAdminPages,
    this.customPages,
    this.program = 'FRC',
    this.serverVersion = '',
    ApiKeysModel? apiKeys,
    this.statboticsBaseUrl = 'https://api.statbotics.io',
    this.match13BaseUrl = 'https://actions.match13.com',
    this.theme,
    this.themes = const [],
    this.activeThemeName = '',
  }) : apiKeys = apiKeys ?? ApiKeysModel();

  factory AppSettingsModel.fromJson(Map<String, dynamic> json) {
    final settingsMap = json['settings'] is Map
        ? (json['settings'] as Map<String, dynamic>)
        : json;

    List<String> parseList(dynamic raw, List<String> fallback) {
      if (raw is List) {
        return raw.map((e) => e.toString()).toList();
      }
      return fallback;
    }

    ApiKeysModel parseApiKeys(dynamic raw) {
      if (raw is Map<String, dynamic>) {
        return ApiKeysModel.fromJson(raw);
      }
      return ApiKeysModel();
    }

    ThemePresetModel? parseTheme(dynamic raw) {
      if (raw is Map<String, dynamic>) {
        return ThemePresetModel.fromJson(raw);
      }
      return null;
    }

    List<ThemePresetModel> parseThemes(dynamic raw) {
      if (raw is List) {
        return raw
            .whereType<Map<String, dynamic>>()
            .map((e) => ThemePresetModel.fromJson(e))
            .toList();
      }
      return const [];
    }

    final parsedTheme = parseTheme(settingsMap['theme']);
    final parsedThemes = parseThemes(settingsMap['themes']);
    final activeThemeName =
        settingsMap['activeThemeName']?.toString() ?? (parsedTheme?.name ?? '');
    bool parseBool(dynamic val) {
      if (val == null) return false;
      if (val is bool) return val;
      if (val is num) return val != 0;
      if (val is String) {
        final s = val.trim().toLowerCase();
        return s == 'true' || s == '1' || s == 'yes' || s == 'on';
      }
      return false;
    }

    final rawxP = settingsMap['useMatch13xP'] ??
        settingsMap['use_match13_xP'] ??
        settingsMap['use_match13_xp'] ??
        settingsMap['match13xP'] ??
        settingsMap['usexP'] ??
        settingsMap['use_xp'] ??
        settingsMap['match13_xp'] ??
        settingsMap['useMatch13Exp'] ??
        settingsMap['use_match13_exp'] ??
        settingsMap['match13Exp'] ??
        settingsMap['useMatch13'] ??
        settingsMap['useExp'] ??
        settingsMap['use_exp'] ??
        settingsMap['match13_exp'] ??
        json['useMatch13xP'] ??
        json['use_match13_xP'] ??
        json['use_match13_xp'] ??
        json['match13xP'] ??
        json['usexP'] ??
        json['useMatch13Exp'] ??
        json['use_match13_exp'] ??
        json['match13Exp'] ??
        json['useMatch13'] ??
        json['useExp'];

    final rawEpa = settingsMap['useStatboticsEpa'] ??
        settingsMap['use_statbotics_epa'] ??
        settingsMap['statboticsEpa'] ??
        settingsMap['useStatbotics'] ??
        settingsMap['useEpa'] ??
        settingsMap['use_epa'] ??
        json['useStatboticsEpa'] ??
        json['use_statbotics_epa'] ??
        json['statboticsEpa'] ??
        json['useStatbotics'] ??
        json['useEpa'];

    final rawOpr = settingsMap['useTbaOpr'] ??
        settingsMap['use_tba_opr'] ??
        settingsMap['tbaOpr'] ??
        settingsMap['useTba'] ??
        settingsMap['useOpr'] ??
        settingsMap['use_opr'] ??
        json['useTbaOpr'] ??
        json['use_tba_opr'] ??
        json['tbaOpr'] ??
        json['useTba'] ??
        json['useOpr'];

    return AppSettingsModel(
      year: (settingsMap['year'] as num?)?.toInt() ?? DateTime.now().year,
      eventCode: settingsMap['eventCode']?.toString() ?? '',
      alternateEventCode: settingsMap['alternateEventCode']?.toString(),
      eventKey: settingsMap['eventKey']?.toString() ?? '',
      timezone: settingsMap['timezone']?.toString() ?? 'America/New_York',
      chatEnabled: settingsMap['chatEnabled'] != false,
      matchPredictionsEnabled: () {
        final raw = settingsMap['matchPredictionsEnabled'] ??
            json['matchPredictionsEnabled'];
        if (raw == null) return null;
        if (raw is bool) return raw;
        return parseBool(raw);
      }(),
      scoutsSeeOwnAccuracy: () {
        final raw = settingsMap['scoutsSeeOwnAccuracy'] ?? json['scoutsSeeOwnAccuracy'];
        if (raw == null) return null;
        if (raw is bool) return raw;
        return parseBool(raw);
      }(),
      showScoutDeviceStatus: () {
        final raw = settingsMap['showScoutDeviceStatus'] ?? json['showScoutDeviceStatus'];
        if (raw == null) return null;
        if (raw is bool) return raw;
        return parseBool(raw);
      }(),
      dataPublic: () {
        final raw = settingsMap['dataPublic'] ?? json['dataPublic'];
        if (raw == null) return null;
        if (raw is bool) return raw;
        return parseBool(raw);
      }(),
      dataPublicIncludeNotes: () {
        final raw = settingsMap['dataPublicIncludeNotes'] ??
            json['dataPublicIncludeNotes'];
        if (raw == null) return null;
        if (raw is bool) return raw;
        return parseBool(raw);
      }(),
      registrationLocked: parseBool(
          settingsMap['registrationLocked'] ?? json['registrationLocked']),
      selfRegisterRoles: (settingsMap['selfRegisterRoles'] is List)
          ? (settingsMap['selfRegisterRoles'] as List)
              .map((e) => e.toString().toUpperCase())
              .toList()
          : null,
      useStatboticsEpa: parseBool(rawEpa),
      useMatch13xP: parseBool(rawxP),
      useTbaOpr: parseBool(rawOpr),
      recencyBias: settingsMap['recencyBias'] is Map
          ? RecencyBiasSettingsModel.fromJson(
              Map<String, dynamic>.from(settingsMap['recencyBias'] as Map))
          : null,
      scoutPages: parseList(settingsMap['scoutPages'], defaultScoutPages),
      analyticsPages:
          parseList(settingsMap['analyticsPages'], defaultAnalyticsPages),
      adminPages: parseList(settingsMap['adminPages'], defaultAdminPages),
      customPages: settingsMap['customPages'] is List
          ? (settingsMap['customPages'] as List)
              .map((e) => e.toString())
              .toList()
          : null,
      program: settingsMap['program']?.toString() ??
          json['program']?.toString() ??
          'FRC',
      serverVersion: json['version']?.toString() ??
          json['serverVersion']?.toString() ??
          '',
      apiKeys: parseApiKeys(settingsMap['apiKeys']),
      statboticsBaseUrl: settingsMap['statboticsBaseUrl']?.toString() ??
          'https://api.statbotics.io',
      match13BaseUrl: settingsMap['match13BaseUrl']?.toString() ??
          'https://actions.match13.com',
      theme: parsedTheme,
      themes: parsedThemes,
      activeThemeName: activeThemeName,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'year': year,
      'eventCode': eventCode,
      if (alternateEventCode != null) 'alternateEventCode': alternateEventCode,
      'eventKey': eventKey,
      'timezone': timezone,
      'chatEnabled': chatEnabled,
      if (matchPredictionsEnabled != null)
        'matchPredictionsEnabled': matchPredictionsEnabled,
      if (scoutsSeeOwnAccuracy != null) 'scoutsSeeOwnAccuracy': scoutsSeeOwnAccuracy,
      if (showScoutDeviceStatus != null) 'showScoutDeviceStatus': showScoutDeviceStatus,
      if (dataPublic != null) 'dataPublic': dataPublic,
      if (dataPublicIncludeNotes != null)
        'dataPublicIncludeNotes': dataPublicIncludeNotes,
      'registrationLocked': registrationLocked,
      if (selfRegisterRoles != null) 'selfRegisterRoles': selfRegisterRoles,
      'useStatboticsEpa': useStatboticsEpa,
      'useMatch13xP': useMatch13xP,
      'useTbaOpr': useTbaOpr,
      if (recencyBias != null) 'recencyBias': recencyBias!.toJson(),
      'scoutPages': scoutPages,
      'analyticsPages': analyticsPages,
      'adminPages': adminPages,
      if (customPages != null) 'customPages': customPages,
      'program': program,
      'serverVersion': serverVersion,
      'apiKeys': apiKeys.toJson(),
      'statboticsBaseUrl': statboticsBaseUrl,
      'match13BaseUrl': match13BaseUrl,
      if (theme != null) 'theme': theme!.toJson(),
      'themes': themes.map((t) => t.toJson()).toList(),
      'activeThemeName': activeThemeName,
    };
  }

  AppSettingsModel copyWith({
    int? year,
    String? eventCode,
    String? alternateEventCode,
    String? eventKey,
    String? timezone,
    bool? chatEnabled,
    bool? matchPredictionsEnabled,
    bool? scoutsSeeOwnAccuracy,
    bool? showScoutDeviceStatus,
    bool? dataPublic,
    bool? dataPublicIncludeNotes,
    bool? registrationLocked,
    List<String>? selfRegisterRoles,
    bool? useStatboticsEpa,
    bool? useMatch13xP,
    bool? useTbaOpr,
    RecencyBiasSettingsModel? recencyBias,
    List<String>? scoutPages,
    List<String>? analyticsPages,
    List<String>? adminPages,
    List<String>? customPages,
    String? program,
    String? serverVersion,
    ApiKeysModel? apiKeys,
    String? statboticsBaseUrl,
    String? match13BaseUrl,
    ThemePresetModel? theme,
    List<ThemePresetModel>? themes,
    String? activeThemeName,
  }) {
    return AppSettingsModel(
      year: year ?? this.year,
      eventCode: eventCode ?? this.eventCode,
      alternateEventCode: alternateEventCode ?? this.alternateEventCode,
      eventKey: eventKey ?? this.eventKey,
      timezone: timezone ?? this.timezone,
      chatEnabled: chatEnabled ?? this.chatEnabled,
      matchPredictionsEnabled:
          matchPredictionsEnabled ?? this.matchPredictionsEnabled,
      scoutsSeeOwnAccuracy: scoutsSeeOwnAccuracy ?? this.scoutsSeeOwnAccuracy,
      showScoutDeviceStatus: showScoutDeviceStatus ?? this.showScoutDeviceStatus,
      dataPublic: dataPublic ?? this.dataPublic,
      dataPublicIncludeNotes:
          dataPublicIncludeNotes ?? this.dataPublicIncludeNotes,
      registrationLocked: registrationLocked ?? this.registrationLocked,
      selfRegisterRoles: selfRegisterRoles ?? this.selfRegisterRoles,
      useStatboticsEpa: useStatboticsEpa ?? this.useStatboticsEpa,
      useMatch13xP: useMatch13xP ?? this.useMatch13xP,
      useTbaOpr: useTbaOpr ?? this.useTbaOpr,
      recencyBias: recencyBias ?? this.recencyBias,
      scoutPages: scoutPages ?? this.scoutPages,
      analyticsPages: analyticsPages ?? this.analyticsPages,
      adminPages: adminPages ?? this.adminPages,
      customPages: customPages ?? this.customPages,
      program: program ?? this.program,
      serverVersion: serverVersion ?? this.serverVersion,
      apiKeys: apiKeys ?? this.apiKeys,
      statboticsBaseUrl: statboticsBaseUrl ?? this.statboticsBaseUrl,
      match13BaseUrl: match13BaseUrl ?? this.match13BaseUrl,
      theme: theme ?? this.theme,
      themes: themes ?? this.themes,
      activeThemeName: activeThemeName ?? this.activeThemeName,
    );
  }
}

class ConfigRevisionModel {
  final String id;
  final int teamNumber;
  final String program;
  final String configKind;
  final int version;
  final String title;
  final String? configJson;
  final String? changeSummary;
  final String? savedByUsername;
  final int fieldCount;
  final String? createdAt;

  ConfigRevisionModel({
    required this.id,
    required this.teamNumber,
    required this.program,
    required this.configKind,
    required this.version,
    required this.title,
    this.configJson,
    this.changeSummary,
    this.savedByUsername,
    required this.fieldCount,
    this.createdAt,
  });

  factory ConfigRevisionModel.fromJson(Map<String, dynamic> json) {
    return ConfigRevisionModel(
      id: json['id']?.toString() ?? '',
      teamNumber: (json['teamNumber'] as num?)?.toInt() ?? 0,
      program: json['program']?.toString() ?? 'FRC',
      configKind: json['configKind']?.toString() ?? 'game',
      version: (json['version'] as num?)?.toInt() ?? 1,
      title: json['title']?.toString() ?? 'Scouting Form',
      configJson: json['configJson']?.toString(),
      changeSummary: json['changeSummary']?.toString(),
      savedByUsername: json['savedByUsername']?.toString(),
      fieldCount: (json['fieldCount'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'teamNumber': teamNumber,
      'program': program,
      'configKind': configKind,
      'version': version,
      'title': title,
      if (configJson != null) 'configJson': configJson,
      if (changeSummary != null) 'changeSummary': changeSummary,
      if (savedByUsername != null) 'savedByUsername': savedByUsername,
      'fieldCount': fieldCount,
      if (createdAt != null) 'createdAt': createdAt,
    };
  }
}

class ConfigSchemaStatusModel {
  final String configKind;
  final int entryCount;
  final int configVersion;
  final List<ScoutingFieldModel> configFields;
  final List<String> dataKeys;
  final List<String> unmatchedDataKeys;
  final List<String> newConfigKeys;

  ConfigSchemaStatusModel({
    required this.configKind,
    required this.entryCount,
    required this.configVersion,
    required this.configFields,
    required this.dataKeys,
    required this.unmatchedDataKeys,
    required this.newConfigKeys,
  });

  factory ConfigSchemaStatusModel.fromJson(Map<String, dynamic> json) {
    List<ScoutingFieldModel> fields = [];
    if (json['configFields'] is List) {
      fields = (json['configFields'] as List)
          .whereType<Map>()
          .map((f) => ScoutingFieldModel.fromJson(Map<String, dynamic>.from(f)))
          .toList();
    }

    List<String> parseStrList(dynamic val) {
      if (val is List) return val.map((e) => e.toString()).toList();
      return [];
    }

    return ConfigSchemaStatusModel(
      configKind: json['configKind']?.toString() ?? 'game',
      entryCount: (json['entryCount'] as num?)?.toInt() ?? 0,
      configVersion: (json['configVersion'] as num?)?.toInt() ?? 1,
      configFields: fields,
      dataKeys: parseStrList(json['dataKeys']),
      unmatchedDataKeys: parseStrList(json['unmatchedDataKeys']),
      newConfigKeys: parseStrList(json['newConfigKeys']),
    );
  }
}

class ConfigMigrationMappingModel {
  final String oldKey;
  final String? newKey;
  final String action; // "map", "keep", "delete"

  ConfigMigrationMappingModel({
    required this.oldKey,
    this.newKey,
    this.action = 'map',
  });

  Map<String, dynamic> toJson() {
    return {
      'oldKey': oldKey,
      'newKey': newKey,
      'action': action,
    };
  }
}

class ConfigMigrationSampleModel {
  final String id;
  final Map<String, dynamic> before;
  final Map<String, dynamic> after;

  ConfigMigrationSampleModel({
    required this.id,
    required this.before,
    required this.after,
  });

  factory ConfigMigrationSampleModel.fromJson(Map<String, dynamic> json) {
    return ConfigMigrationSampleModel(
      id: json['id']?.toString() ?? '',
      before: json['before'] is Map
          ? Map<String, dynamic>.from(json['before'] as Map)
          : {},
      after: json['after'] is Map
          ? Map<String, dynamic>.from(json['after'] as Map)
          : {},
    );
  }
}

class ConfigMigrationPreviewModel {
  final String configKind;
  final int totalEntries;
  final List<ConfigMigrationSampleModel> samples;

  ConfigMigrationPreviewModel({
    required this.configKind,
    required this.totalEntries,
    required this.samples,
  });

  factory ConfigMigrationPreviewModel.fromJson(Map<String, dynamic> json) {
    List<ConfigMigrationSampleModel> sampleList = [];
    if (json['samples'] is List) {
      sampleList = (json['samples'] as List)
          .map((s) =>
              ConfigMigrationSampleModel.fromJson(s as Map<String, dynamic>))
          .toList();
    }

    return ConfigMigrationPreviewModel(
      configKind: json['configKind']?.toString() ?? 'game',
      totalEntries: (json['totalEntries'] as num?)?.toInt() ?? 0,
      samples: sampleList,
    );
  }
}

class ConfigMigrationResultModel {
  final bool success;
  final String configKind;
  final int migratedCount;
  final List<String> updatedKeys;
  final List<String> deletedKeys;
  final List<String> backfilledKeys;

  ConfigMigrationResultModel({
    required this.success,
    required this.configKind,
    required this.migratedCount,
    this.updatedKeys = const [],
    this.deletedKeys = const [],
    this.backfilledKeys = const [],
  });

  factory ConfigMigrationResultModel.fromJson(Map<String, dynamic> json) {
    List<String> parseStrList(dynamic val) {
      if (val is List) return val.map((e) => e.toString()).toList();
      return [];
    }

    return ConfigMigrationResultModel(
      success: json['success'] == true,
      configKind: json['configKind']?.toString() ?? 'game',
      migratedCount: (json['migratedCount'] as num?)?.toInt() ?? 0,
      updatedKeys: parseStrList(json['updatedKeys']),
      deletedKeys: parseStrList(json['deletedKeys']),
      backfilledKeys: parseStrList(json['backfilledKeys']),
    );
  }
}
