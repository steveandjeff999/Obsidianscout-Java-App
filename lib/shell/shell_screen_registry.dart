import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';

import '../screens/dashboard_screen.dart';
import '../screens/match_scout_screen.dart';
import '../screens/pit_scout_screen.dart';
import '../screens/qual_scout_screen.dart';
import '../screens/graphs_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/chat_screen.dart';
import '../screens/alliance_selection_screen.dart';
import '../screens/teams_list_screen.dart';
import '../screens/match_list_screen.dart';
import '../screens/config_editor_screen.dart';
import '../screens/prescout_screen.dart';
import '../screens/all_data_screen.dart';
import '../screens/match_data_screen.dart';
import '../screens/pit_data_screen.dart';
import '../screens/qual_data_screen.dart';
import '../screens/data_validation_screen.dart';
import '../screens/scout_history_screen.dart';
import '../screens/custom_analytics_screen.dart';
import '../screens/contact_screen.dart';
import '../screens/predictor_screen.dart';
import '../screens/event_predictor_screen.dart';
import '../screens/users_screen.dart';
import '../screens/cluster_management_screen.dart';
import '../screens/error_reports_screen.dart';
import '../screens/events_screen.dart';
import '../screens/rankings_screen.dart';
import '../screens/qual_rankings_screen.dart';
import '../screens/theme_editor_screen.dart';
import '../screens/my_assignments_screen.dart';
import '../screens/scout_assignments_screen.dart';
import '../screens/match_planning_screen.dart';
import '../screens/match_checklist_screen.dart';
import '../screens/battery_tracker_screen.dart';
import '../screens/team_shared_links_screen.dart';
import '../screens/pick_list_screen.dart';
import '../screens/match_predictions_screen.dart';
import '../screens/analytics_screen.dart';
import '../screens/compare_screen.dart';
import '../screens/projected_rankings_screen.dart';
import '../screens/scouter_report_screen.dart';
import '../screens/alliances_screen.dart';
import '../screens/default_configs_screen.dart';
import '../screens/config_schema_screens.dart';
import '../screens/migration_screen.dart';
import '../screens/fcm_settings_screen.dart';
import '../screens/banners_screen.dart';
import '../screens/event_info_screen.dart';
import '../screens/storage_manager_screen.dart';
import '../screens/backup_screen.dart';
import '../screens/load_profiler_screen.dart';
import '../screens/server_insights_screen.dart';
import '../screens/redis_status_screen.dart';
import '../screens/docs_screen.dart';
import '../screens/tutorials_screen.dart';
import '../screens/public_data_screen.dart';
import '../screens/agent_review_screen.dart';
import '../screens/assistant_features_screen.dart';
import '../screens/assistant_screen.dart';
import '../screens/automations_screen.dart';
import '../screens/my_stats_screen.dart';
import '../screens/playoff_bracket_screen.dart';
import '../screens/match_briefing_screen.dart';

class MatchScoutParams {
  final String? matchKey;
  final int? matchNumber;
  final int? targetTeamNumber;
  final String? sourceAssignmentId;

  const MatchScoutParams({
    this.matchKey,
    this.matchNumber,
    this.targetTeamNumber,
    this.sourceAssignmentId,
  });
}

class PitScoutParams {
  final int? targetTeamNumber;
  final String? sourceAssignmentId;

  const PitScoutParams({
    this.targetTeamNumber,
    this.sourceAssignmentId,
  });
}

class QualScoutParams {
  final String? matchKey;
  final int? matchNumber;
  final String? allianceColor;
  final int? targetTeamNumber;
  final String? sourceAssignmentId;

  const QualScoutParams({
    this.matchKey,
    this.matchNumber,
    this.allianceColor,
    this.targetTeamNumber,
    this.sourceAssignmentId,
  });
}

/// Registry providing screen definitions, titles, icons, page IDs, and widget builders for the shell.
class ShellScreenRegistry {
  ShellScreenRegistry._();

  /// Total number of shell screens (indices 0 to [screenCount] - 1).
  static const int screenCount = 65;

  static const List<String> titleKeys = [
    'nav.dashboard',
    'nav.match_scout',
    'nav.pit_scout',
    'nav.qual_scout',
    'nav.graphs',
    'nav.settings_cache',
    'nav.team_chat',
    'nav.alliance_selection',
    'nav.teams',
    'nav.matches',
    'nav.config_editor',
    'nav.prescout',
    'nav.all_data',
    'nav.match_data',
    'nav.pit_data',
    'nav.qual_data',
    'nav.data_validation',
    'nav.scout_history',
    'nav.custom_analytics',
    'nav.contact',
    'nav.predictor',
    'nav.event_predictor',
    'nav.users',
    'nav.cluster_management',
    'nav.error_reports',
    'events.title',
    'rankings.title',
    'qual_rankings.title',
    'nav.theme_editor',
    'nav.my_assignments',
    'nav.scout_assignments',
    'nav.match_planning',
    'nav.shared_links',
    'nav.match_checklist',
    'nav.battery_tracker',
    'nav.pick_list',
    'nav.match_predictions',
    'analytics.title',
    'nav.compare',
    'nav.projected_rankings',
    'nav.scouter-report',
    'nav.alliances',
    'nav.default_configs',
    'nav.schema_history',
    'nav.config_migration',
    'nav.migration',
    'nav.fcm_settings',
    'nav.banners',
    'nav.storage_manager',
    'nav.backup',
    'nav.prediction_leaderboard',
    'nav.event_info',
    'nav.load_profiler',
    'nav.server_insights',
    'nav.redis_status',
    'nav.docs',
    'nav.tutorials',
    'nav.public_data',
    'nav.assistant',
    'nav.my_stats',
    'nav.agent_review',
    'nav.automations',
    'nav.assistant_features',
    'nav.playoff_bracket',
    'nav.match_briefing',
  ];

  static const List<String> subtitleKeys = [
    'subtitle.dashboard',
    'subtitle.match_scout',
    'subtitle.pit_scout',
    'subtitle.qual_scout',
    'subtitle.graphs',
    'subtitle.settings',
    'subtitle.chat',
    'subtitle.alliance_selection',
    'subtitle.teams',
    'subtitle.matches',
    'subtitle.config_editor',
    'subtitle.prescout',
    'subtitle.all_data',
    'subtitle.match_data',
    'subtitle.pit_data',
    'subtitle.qual_data',
    'subtitle.data_validation',
    'subtitle.scout_history',
    'subtitle.custom_analytics',
    'subtitle.contact',
    'subtitle.predictor',
    'subtitle.event_predictor',
    'subtitle.users',
    'subtitle.cluster_management',
    'subtitle.error_reports',
    'events.notice',
    'rankings.notice',
    'qual_rankings.notice',
    'subtitle.theme_editor',
    'subtitle.my_assignments',
    'subtitle.scout_assignments',
    'subtitle.match_planning',
    'subtitle.shared_links',
    'subtitle.match_checklist',
    'subtitle.battery_tracker',
    'subtitle.pick_list',
    'subtitle.match_predictions',
    'analytics.notice',
    'compare.notice',
    'projected.notice',
    'scouter-report.notice',
    'alliances.create_alliances_with_partner_',
    'subtitle.default_configs',
    'subtitle.schema_history',
    'subtitle.config_migration',
    'migration.notice',
    'subtitle.fcm_settings',
    'banners.subtitle',
    'subtitle.storage_manager',
    'subtitle.backup',
    'leaderboard.notice',
    'event_info.subtitle',
    'subtitle.load_profiler',
    'subtitle.server_insights',
    'subtitle.redis_status',
    'subtitle.docs',
    'subtitle.tutorials',
    'subtitle.public_data',
    'subtitle.assistant',
    'mystats.notice',
    'subtitle.agent_review',
    'subtitle.automations',
    'subtitle.assistant_features',
    'subtitle.playoff_bracket',
    'subtitle.match_briefing',
  ];

  static String getTitleKey(int index) {
    if (index >= 0 && index < titleKeys.length) {
      return titleKeys[index];
    }
    return 'nav.dashboard';
  }

  static String getSubtitleKey(int index) {
    if (index >= 0 && index < subtitleKeys.length) {
      return subtitleKeys[index];
    }
    return 'subtitle.dashboard';
  }

  static String getPageIdForIndex(int index) {
    switch (index) {
      case 0:
        return 'dashboard';
      case 1:
        return 'scout';
      case 2:
        return 'pit-scout';
      case 3:
        return 'qual-scout';
      case 4:
        return 'graphs';
      case 5:
        return 'settings';
      case 6:
        return 'chat';
      case 7:
        return 'alliance-selection';
      case 8:
        return 'teams';
      case 9:
        return 'matches';
      case 10:
        return 'admin-settings';
      case 11:
        return 'prescout';
      case 12:
        return 'all-data';
      case 13:
        return 'match-data';
      case 14:
        return 'pit-data';
      case 15:
        return 'qual-data';
      case 16:
        return 'data-validation';
      case 17:
        return 'scout-history';
      case 18:
        return 'custom-analytics';
      case 19:
        return 'contact';
      case 20:
        return 'predictor';
      case 21:
        return 'event-predictor';
      case 22:
        return 'users';
      case 23:
        return 'cluster-management';
      case 24:
        return 'error-reports';
      case 25:
        return 'events';
      case 26:
        return 'rankings';
      case 27:
        return 'qual-rankings';
      case 28:
        return 'theme-editor';
      case 29:
        return 'my-assignments';
      case 30:
        return 'scout-assignments';
      case 31:
        return 'match-planning';
      case 32:
        return 'shared-links';
      case 33:
        return 'match-checklist';
      case 34:
        return 'battery-tracker';
      case 35:
        return 'pick-list';
      case 36:
        return 'match-predictions';
      case 37:
        return 'analytics';
      case 38:
        return 'compare';
      case 39:
        return 'projected-rankings';
      case 40:
        return 'scouter-report';
      case 41:
        return 'alliances';
      case 42:
        return 'default-configs';
      case 43:
        return 'schema-history';
      case 44:
        return 'config-migration';
      case 45:
        return 'migration';
      case 46:
        return 'fcm-settings';
      case 47:
        return 'banners';
      case 48:
        return 'storage-manager';
      case 49:
        return 'backup';
      case 50:
        return 'prediction-leaderboard';
      case 51:
        return 'event-info';
      case 52:
        return 'load-profiler';
      case 53:
        return 'server-insights';
      case 54:
        return 'redis-status';
      case 55:
        return 'docs';
      case 56:
        return 'tutorials';
      case 57:
        return 'public-data';
      case 58:
        return 'assistant';
      case 59:
        return 'my-stats';
      case 60:
        return 'agent-review';
      case 61:
        return 'automations';
      case 62:
        return 'assistant-features';
      case 63:
        return 'playoff-bracket';
      case 64:
        return 'match-briefing';
      default:
        return 'dashboard';
    }
  }

  /// Website addresses whose page has another name in the app.
  static const Map<String, int> _sitePages = {'config': 5, 'assignments': 30, 'team': 8, 'index': 0};

  /// The page for a website address such as `/pick-list`, or null when the app has none.
  static int? indexForPath(String path) {
    final name = (Uri.tryParse(path)?.path ?? '').replaceAll(RegExp(r'^/+|/+$|\.html$'), '');
    if (name.isEmpty) return 0;
    if (_sitePages[name] case final i?) return i;
    for (var i = 0; i < screenCount; i++) {
      if (getPageIdForIndex(i) == name) return i;
    }
    return null;
  }

  /// The website address of a page, the way the assistant knows it.
  static String pathForIndex(int index) => switch (index) {
        5 => '/config',
        30 => '/assignments',
        _ => '/${getPageIdForIndex(index)}',
      };

  static IconData getScreenIcon(int index) {
    switch (index) {
      case 0:
        return Icons.dashboard_rounded;
      case 1:
        return Icons.sports_esports_rounded;
      case 2:
        return Icons.build_circle_rounded;
      case 3:
        return Icons.rate_review_rounded;
      case 4:
        return Icons.bar_chart_rounded;
      case 5:
        return Icons.settings_suggest_rounded;
      case 6:
        return Icons.chat_bubble_outline_rounded;
      case 7:
        return Icons.stars_rounded;
      case 8:
        return Icons.groups_rounded;
      case 9:
        return Icons.event_note_rounded;
      case 10:
        return Icons.tune_rounded;
      case 11:
        return Icons.history_edu_rounded;
      case 12:
        return Icons.dataset_rounded;
      case 13:
        return Icons.table_chart_rounded;
      case 14:
        return Icons.engineering_rounded;
      case 15:
        return Icons.insights_rounded;
      case 16:
        return Icons.fact_check_rounded;
      case 17:
        return Icons.history_rounded;
      case 18:
        return Icons.auto_graph_rounded;
      case 19:
        return Icons.contact_support_rounded;
      case 20:
        return Icons.auto_awesome_rounded;
      case 21:
        return Icons.leaderboard_rounded;
      case 22:
        return Icons.manage_accounts_rounded;
      case 23:
        return Icons.hub_rounded;
      case 24:
        return Icons.bug_report_rounded;
      case 25:
        return Icons.event_rounded;
      case 26:
        return Icons.leaderboard_rounded;
      case 27:
        return Icons.stars_rounded;
      case 28:
        return Icons.palette_rounded;
      case 29:
        return Icons.assignment_ind_rounded;
      case 30:
        return Icons.assignment_rounded;
      case 31:
        return Icons.draw_rounded;
      case 32:
        return Icons.share_rounded;
      case 33:
        return Icons.checklist_rounded;
      case 34:
        return Icons.battery_charging_full_rounded;
      case 35:
        return Icons.format_list_numbered_rounded;
      case 36:
        return Icons.emoji_events_rounded;
      case 37:
        return Icons.insert_chart_rounded;
      case 38:
        return Icons.compare_arrows_rounded;
      case 39:
        return Icons.trending_up_rounded;
      case 40:
        return Icons.summarize_rounded;
      case 41:
        return Icons.handshake_rounded;
      case 42:
        return Icons.library_books_rounded;
      case 43:
        return Icons.history_edu_rounded;
      case 44:
        return Icons.sync_alt_rounded;
      case 45:
        return Icons.move_down_rounded;
      case 46:
        return Icons.notifications_active_rounded;
      case 47:
        return Icons.campaign_rounded;
      case 48:
        return Icons.storage_rounded;
      case 49:
        return Icons.import_export_rounded;
      case 50:
        return Icons.emoji_events_outlined;
      case 51:
        return Icons.campaign_outlined;
      case 52:
        return Icons.speed_rounded;
      case 53:
        return Icons.insights_rounded;
      case 54:
        return Icons.memory_rounded;
      case 55:
        return Icons.menu_book_rounded;
      case 56:
        return Icons.school_rounded;
      case 57:
        return Icons.public_rounded;
      case 58:
        return Icons.auto_awesome_rounded;
      case 60:
        return Icons.rate_review_rounded;
      case 61:
        return Icons.bolt_rounded;
      case 62:
        return Icons.checklist_rounded;
      case 63:
        return Icons.account_tree_rounded;
      case 64:
        return Icons.assignment_ind_rounded;
      default:
        return Icons.dashboard_rounded;
    }
  }

  static String getScreenDisplayName(BuildContext context, int index) {
    switch (index) {
      case 0:
        return context.tr('nav.dashboard', 'Dashboard');
      case 1:
        return context.tr('nav.scout', context.tr('nav.match_scout', 'Scout'));
      case 2:
        return context.tr(
            'nav.pit-scout', context.tr('nav.pit_scout', 'Pit Scout'));
      case 3:
        return context.tr(
            'nav.qual-scout', context.tr('nav.qual_scout', 'Qual Scout'));
      case 4:
        return context.tr('nav.graphs', 'Graphs');
      case 5:
        return context.tr(
            'nav.settings', context.tr('nav.settings_cache', 'Settings'));
      case 6:
        return context.tr('nav.chat', 'Chat');
      case 7:
        return context.tr('nav.alliance-selection',
            context.tr('nav.alliance_selection', 'Alliance Selection'));
      case 8:
        return context.tr('nav.teams', 'Teams');
      case 9:
        return context.tr('nav.matches', 'Matches');
      case 10:
        return context.tr('nav.admin-settings', 'Admin Settings');
      case 11:
        return context.tr('nav.prescout', 'Prescouting');
      case 12:
        return context.tr(
            'nav.all-data', context.tr('nav.all_data', 'All Data'));
      case 13:
        return context.tr(
            'nav.match-data', context.tr('nav.match_data', 'Match Data'));
      case 14:
        return context.tr(
            'nav.pit-data', context.tr('nav.pit_data', 'Pit Data'));
      case 15:
        return context.tr(
            'nav.qual-data', context.tr('nav.qual_data', 'Qual Data'));
      case 16:
        return context.tr('nav.data-validation',
            context.tr('nav.data_validation', 'Data Validation'));
      case 17:
        return context.tr('nav.scout-history',
            context.tr('nav.scout_history', 'Scout History'));
      case 18:
        return context.tr(
            'nav.custom_analytics', context.tr('nav.analytics', 'Analytics'));
      case 19:
        return context.tr('nav.contact', 'Contact');
      case 20:
        return context.tr('nav.predictor', 'Predictor');
      case 21:
        return context.tr('nav.event-predictor',
            context.tr('nav.event_predictor', 'Event Predictor'));
      case 22:
        return context.tr('nav.users', 'Users');
      case 23:
        return context.tr('nav.cluster-management',
            context.tr('nav.cluster_management', 'Server Management'));
      case 24:
        return context.tr('nav.error-reports',
            context.tr('nav.error_reports', 'Error Reports'));
      case 25:
        return context.tr('events.title', 'Events');
      case 26:
        return context.tr('nav.rankings', 'Rankings');
      case 27:
        return context.tr('nav.qual_rankings', 'Qual Rankings');
      case 28:
        return context.tr('nav.theme_editor', 'Team Theme Customizer');
      case 29:
        return context.tr('nav.my_assignments', 'My Assignments');
      case 30:
        return context.tr('nav.assignments', 'Scout Assignments');
      case 31:
        return context.tr('nav.match_planning', 'Match Planning');
      case 32:
        return context.tr('nav.shared_links', 'Shared Links');
      case 33:
        return context.tr('nav.match_checklist', 'Match Checklist');
      case 34:
        return context.tr('nav.battery_tracker', 'Battery Tracker');
      case 35:
        return context.tr('nav.pick_list', 'Pick List');
      case 36:
        return context.tr('nav.match_predictions', 'Match Predictions');
      case 37:
        return context.tr('nav.analytics', 'Analytics');
      case 38:
        return context.tr('nav.compare', 'Compare Teams');
      case 39:
        return context.tr('nav.projected_rankings', 'Projected Rankings');
      case 40:
        return context.tr('nav.scouter-report', 'Scout Report');
      case 41:
        return context.tr('nav.alliances', 'Alliances');
      case 42:
        return context.tr('nav.default_configs', 'Default Configs');
      case 43:
        return context.tr('nav.schema_history', 'Schema History');
      case 44:
        return context.tr('nav.config_migration', 'Config Data Migration');
      case 45:
        return context.tr('nav.migration', 'Migration');
      case 46:
        return context.tr('nav.fcm_settings', 'FCM Push Settings');
      case 47:
        return context.tr('nav.banners', 'Banners');
      case 48:
        return context.tr('nav.storage_manager', 'Storage Manager');
      case 49:
        return context.tr('nav.backup', 'Data Sharing');
      case 50:
        return context.tr(
            'nav.prediction_leaderboard', 'Prediction Leaderboard');
      case 51:
        return context.tr('nav.event_info', 'Event Info');
      case 52:
        return context.tr('nav.load-profiler',
            context.tr('nav.load_profiler', 'Load Profiler'));
      case 53:
        return context.tr('nav.server_insights', 'Server Insights');
      case 54:
        return context.tr('nav.redis-status', context.tr('nav.redis_status', 'Redis Cache'));
      case 55:
        return context.tr('nav.docs', 'Docs');
      case 56:
        return context.tr('nav.tutorials', 'Tutorials');
      case 57:
        return context.tr('nav.public_data', 'Public Data');
      case 58:
        return context.tr('nav.assistant', 'Assistant');
      case 59:
        return context.tr('nav.my_stats', 'My Stats');
      case 60:
        return context.tr('nav.agent_review', 'Assistant Reviews');
      case 61:
        return context.tr('nav.automations', 'Automations');
      case 62:
        return context.tr('nav.assistant_features', 'Assistant Features');
      case 63:
        return context.tr('nav.playoff_bracket', 'Playoff Bracket');
      case 64:
        return context.tr('nav.match_briefing', 'Match Briefing');
      default:
        return 'Dashboard';
    }
  }

  static Widget buildScreenByIndex({
    required int screenIndex,
    required ApiService apiService,
    required bool isTabActive,
    required int currentIndex,
    required bool isBarsVisible,
    String? chatChannel,
    String? pendingChatChannel,
    MatchScoutParams? pendingMatchParams,
    PitScoutParams? pendingPitParams,
    QualScoutParams? pendingQualParams,
    required void Function(int index) onNavigateScreen,
    required VoidCallback onOpenQrScanner,
    required Future<void> Function() onLogout,
    required void Function(
            {String? matchKey,
            int? matchNumber,
            int? targetTeamNumber,
            String? sourceAssignmentId})
        onNavigateToMatchScout,
    required void Function({int? targetTeamNumber, String? sourceAssignmentId})
        onNavigateToPitScout,
    required void Function(
            {String? matchKey,
            int? matchNumber,
            String? allianceColor,
            int? targetTeamNumber,
            String? sourceAssignmentId})
        onNavigateToQualScout,
  }) {
    final agentOn = apiService.hasPageAccess('agent-review');
    switch (screenIndex) {
      case 0:
        return DashboardScreen(
          apiService: apiService,
          onNavigateMatch: () => onNavigateScreen(1),
          onNavigatePit: () => onNavigateScreen(2),
          onNavigateAnalytics: () => onNavigateScreen(4),
          onNavigateQrScanner: onOpenQrScanner,
          onNavigateAlliance: () => onNavigateScreen(7),
          onNavigatePrescout: () => onNavigateScreen(11),
          onNavigateHistory: () => onNavigateScreen(17),
          onNavigateScreen: onNavigateScreen,
          isVisible: isTabActive && currentIndex == 0,
          isBarsVisible: isBarsVisible,
        );
      case 1:
        return MatchScoutScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 1,
          isBarsVisible: isBarsVisible,
          initialMatchKey: pendingMatchParams?.matchKey,
          initialMatchNumber: pendingMatchParams?.matchNumber,
          initialTargetTeamNumber: pendingMatchParams?.targetTeamNumber,
          sourceAssignmentId: pendingMatchParams?.sourceAssignmentId,
        );
      case 2:
        return PitScoutScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 2,
          isBarsVisible: isBarsVisible,
          initialTargetTeamNumber: pendingPitParams?.targetTeamNumber,
          sourceAssignmentId: pendingPitParams?.sourceAssignmentId,
        );
      case 3:
        return QualScoutScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 3,
          isBarsVisible: isBarsVisible,
          initialMatchKey: pendingQualParams?.matchKey,
          initialMatchNumber: pendingQualParams?.matchNumber,
          initialAllianceColor: pendingQualParams?.allianceColor,
          initialTargetTeamNumber: pendingQualParams?.targetTeamNumber,
          sourceAssignmentId: pendingQualParams?.sourceAssignmentId,
        );
      case 4:
        return GraphsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 4,
          isBarsVisible: isBarsVisible,
        );
      case 5:
        return SettingsScreen(
          apiService: apiService,
          onLogout: onLogout,
          onNavigateConfigEditor: () => onNavigateScreen(10),
          onNavigateUsers: () => onNavigateScreen(22),
          onNavigateErrorReports: () => onNavigateScreen(24),
          onNavigateLoadProfiler: () => onNavigateScreen(52),
          onNavigateServerInsights: () => onNavigateScreen(53),
          onNavigateRedisStatus: () => onNavigateScreen(54),
          onNavigateThemeEditor: () => onNavigateScreen(28),
          isVisible: isTabActive && currentIndex == 5,
          isBarsVisible: isBarsVisible,
        );
      case 6:
        return ChatScreen(
          apiService: apiService,
          initialChannel: chatChannel ?? pendingChatChannel,
          isVisible: isTabActive && currentIndex == 6,
          isBarsVisible: isBarsVisible,
        );
      case 7:
        return AllianceSelectionScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 7,
          isBarsVisible: isBarsVisible,
        );
      case 8:
        return TeamsListScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 8,
          isBarsVisible: isBarsVisible,
        );
      case 9:
        return MatchListScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 9,
          isBarsVisible: isBarsVisible,
        );
      case 10:
        return ConfigEditorScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 10,
          isBarsVisible: isBarsVisible,
        );
      case 11:
        return PrescoutScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 11,
          isBarsVisible: isBarsVisible,
        );
      case 12:
        return AllDataScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 12,
          isBarsVisible: isBarsVisible,
        );
      case 13:
        return MatchDataScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 13,
          isBarsVisible: isBarsVisible,
        );
      case 14:
        return PitDataScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 14,
          isBarsVisible: isBarsVisible,
        );
      case 15:
        return QualDataScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 15,
          isBarsVisible: isBarsVisible,
        );
      case 16:
        return DataValidationScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 16,
          isBarsVisible: isBarsVisible,
        );
      case 17:
        return ScoutHistoryScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 17,
          isBarsVisible: isBarsVisible,
        );
      case 18:
        return CustomAnalyticsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 18,
          isBarsVisible: isBarsVisible,
        );
      case 19:
        return ContactScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 19,
          isBarsVisible: isBarsVisible,
        );
      case 20:
        return PredictorScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 20,
          isBarsVisible: isBarsVisible,
        );
      case 21:
        return EventPredictorScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 21,
          isBarsVisible: isBarsVisible,
        );
      case 22:
        return UsersScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 22,
          isBarsVisible: isBarsVisible,
        );
      case 23:
        return ClusterManagementScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 23,
          isBarsVisible: isBarsVisible,
          onNavigateErrorReports: () => onNavigateScreen(24),
          onNavigateLoadProfiler: () => onNavigateScreen(52),
          onNavigateServerInsights: () => onNavigateScreen(53),
          onNavigateRedisStatus: () => onNavigateScreen(54),
        );
      case 24:
        return ErrorReportsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 24,
          isBarsVisible: isBarsVisible,
          onNavigateCluster: () => onNavigateScreen(23),
        );
      case 25:
        return EventsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 25,
          isBarsVisible: isBarsVisible,
        );
      case 26:
        return RankingsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 26,
          isBarsVisible: isBarsVisible,
        );
      case 27:
        return QualRankingsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 27,
          isBarsVisible: isBarsVisible,
        );
      case 28:
        return ThemeEditorScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 28,
          isBarsVisible: isBarsVisible,
          onBack: () => onNavigateScreen(5),
        );
      case 29:
        return MyAssignmentsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 29,
          isBarsVisible: isBarsVisible,
          onNavigateMatch: (matchKey, matchNum, teamNum, assignmentId) {
            onNavigateToMatchScout(
              matchKey: matchKey,
              matchNumber: matchNum,
              targetTeamNumber: teamNum,
              sourceAssignmentId: assignmentId,
            );
          },
          onNavigatePit: (teamNum, assignmentId) {
            onNavigateToPitScout(
              targetTeamNumber: teamNum,
              sourceAssignmentId: assignmentId,
            );
          },
          onNavigateQual:
              (matchKey, matchNum, allianceColor, teamNum, assignmentId) {
            onNavigateToQualScout(
              matchKey: matchKey,
              matchNumber: matchNum,
              allianceColor: allianceColor,
              targetTeamNumber: teamNum,
              sourceAssignmentId: assignmentId,
            );
          },
        );
      case 30:
        return ScoutAssignmentsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 30,
          isBarsVisible: isBarsVisible,
        );
      case 31:
        return MatchPlanningScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 31,
          isBarsVisible: isBarsVisible,
        );
      case 32:
        return TeamSharedLinksScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 32,
          isBarsVisible: isBarsVisible,
        );
      case 33:
        return MatchChecklistScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 33,
          isBarsVisible: isBarsVisible,
          onOpenSettings: () => onNavigateScreen(5),
        );
      case 34:
        return BatteryTrackerScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 34,
          isBarsVisible: isBarsVisible,
          onOpenSettings: () => onNavigateScreen(5),
          onOpenChecklist: () => onNavigateScreen(33),
        );
      case 35:
        return PickListScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 35,
          isBarsVisible: isBarsVisible,
        );
      case 36:
        return MatchPredictionsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 36,
          isBarsVisible: isBarsVisible,
        );
      case 37:
        return AnalyticsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 37,
          isBarsVisible: isBarsVisible,
        );
      case 38:
        return CompareScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 38,
          isBarsVisible: isBarsVisible,
        );
      case 39:
        return ProjectedRankingsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 39,
          isBarsVisible: isBarsVisible,
        );
      case 40:
        return ScouterReportScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 40,
          isBarsVisible: isBarsVisible,
        );
      case 41:
        return AlliancesScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 41,
          isBarsVisible: isBarsVisible,
        );
      case 42:
        return DefaultConfigsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 42,
          isBarsVisible: isBarsVisible,
        );
      case 43:
        return SchemaHistoryScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 43,
          isBarsVisible: isBarsVisible,
          onOpenMigration: () => onNavigateScreen(44),
          onOpenFormEditor: () => onNavigateScreen(10),
        );
      case 44:
        return ConfigMigrationScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 44,
          isBarsVisible: isBarsVisible,
          onOpenHistory: () => onNavigateScreen(43),
        );
      case 45:
        return MigrationScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 45,
          isBarsVisible: isBarsVisible,
        );
      case 46:
        return FcmSettingsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 46,
          isBarsVisible: isBarsVisible,
        );
      case 47:
        return BannersScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 47,
          isBarsVisible: isBarsVisible,
        );
      case 48:
        return StorageManagerScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 48,
          isBarsVisible: isBarsVisible,
        );
      case 49:
        return BackupScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 49,
          isBarsVisible: isBarsVisible,
        );
      case 50:
        return MatchPredictionsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 50,
          isBarsVisible: isBarsVisible,
          initialTab: 1,
        );
      case 51:
        return EventInfoScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 51,
          isBarsVisible: isBarsVisible,
        );
      case 52:
        return LoadProfilerScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 52,
          isBarsVisible: isBarsVisible,
          onNavigateCluster: () => onNavigateScreen(23),
          onNavigateSettings: () => onNavigateScreen(10),
        );
      case 53:
        return ServerInsightsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 53,
          isBarsVisible: isBarsVisible,
          onNavigateLoadProfiler: () => onNavigateScreen(52),
          onNavigateCluster: () => onNavigateScreen(23),
          onNavigateSettings: () => onNavigateScreen(10),
        );
      case 54:
        return RedisStatusScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 54,
          isBarsVisible: isBarsVisible,
          onNavigateCluster: () => onNavigateScreen(23),
          onNavigateSettings: () => onNavigateScreen(10),
        );
      case 55:
        return DocsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 55,
          isBarsVisible: isBarsVisible,
        );
      case 56:
        return TutorialsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 56,
          isBarsVisible: isBarsVisible,
          onNavigateScreen: onNavigateScreen,
          onOpenQrScanner: onOpenQrScanner,
        );
      case 57:
        return PublicDataScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 57,
          isBarsVisible: isBarsVisible,
        );
      case 58:
        return AssistantScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 58,
          isBarsVisible: isBarsVisible,
          onOpenReviews: agentOn ? () => onNavigateScreen(60) : null,
          onOpenAutomations: agentOn ? () => onNavigateScreen(61) : null,
          onOpenFeatures: agentOn ? () => onNavigateScreen(62) : null,
          onOpenSettings: () => onNavigateScreen(5),
          buildPage: (index, open) => buildScreenByIndex(
            screenIndex: index,
            apiService: apiService,
            isTabActive: true,
            currentIndex: index,
            isBarsVisible: false,
            pendingMatchParams: open.match,
            pendingPitParams: open.pit,
            pendingQualParams: open.qual,
            onNavigateScreen: open.page,
            onOpenQrScanner: () {},
            onLogout: () async {}, // the assistant's pane never signs anyone out
            onNavigateToMatchScout: ({matchKey, matchNumber, targetTeamNumber, sourceAssignmentId}) => open.scout(
                1, match: MatchScoutParams(matchKey: matchKey, matchNumber: matchNumber, targetTeamNumber: targetTeamNumber, sourceAssignmentId: sourceAssignmentId)),
            onNavigateToPitScout: ({targetTeamNumber, sourceAssignmentId}) =>
                open.scout(2, pit: PitScoutParams(targetTeamNumber: targetTeamNumber, sourceAssignmentId: sourceAssignmentId)),
            onNavigateToQualScout: ({matchKey, matchNumber, allianceColor, targetTeamNumber, sourceAssignmentId}) => open.scout(3,
                qual: QualScoutParams(
                    matchKey: matchKey, matchNumber: matchNumber, allianceColor: allianceColor, targetTeamNumber: targetTeamNumber, sourceAssignmentId: sourceAssignmentId)),
          ),
        );
      case 59:
        return MyStatsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 59,
          isBarsVisible: isBarsVisible,
        );
      case 60:
        return AgentReviewScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 60,
          isBarsVisible: isBarsVisible,
          onOpenAssistant: () => onNavigateScreen(58),
          onOpenFeatures: () => onNavigateScreen(62),
        );
      case 61:
        return AutomationsScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 61,
          isBarsVisible: isBarsVisible,
          onOpenReviews: () => onNavigateScreen(60),
        );
      case 62:
        return AssistantFeaturesScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 62,
          isBarsVisible: isBarsVisible,
          onOpenAssistant: () => onNavigateScreen(58),
          onOpenReviews: () => onNavigateScreen(60),
        );
      case 63:
        return PlayoffBracketScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 63,
          isBarsVisible: isBarsVisible,
        );
      case 64:
        return MatchBriefingScreen(
          apiService: apiService,
          isVisible: isTabActive && currentIndex == 64,
          isBarsVisible: isBarsVisible,
        );
      default:
        return DashboardScreen(
          apiService: apiService,
          onNavigateMatch: () => onNavigateScreen(1),
          onNavigatePit: () => onNavigateScreen(2),
          onNavigateAnalytics: () => onNavigateScreen(4),
          onNavigateQrScanner: onOpenQrScanner,
          onNavigateAlliance: () => onNavigateScreen(7),
          onNavigatePrescout: () => onNavigateScreen(11),
          onNavigateHistory: () => onNavigateScreen(17),
          onNavigateScreen: onNavigateScreen,
          isVisible: isTabActive && currentIndex == 0,
          isBarsVisible: isBarsVisible,
        );
    }
  }
}
