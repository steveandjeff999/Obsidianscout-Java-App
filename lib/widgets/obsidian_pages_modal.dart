import 'package:flutter/material.dart';
import '../theme/obsidian_tokens.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';

class ObsidianPagesModal extends StatelessWidget {
  final ApiService? apiService;
  final int currentIndex;
  final Function(int) onSelectScreen;
  final VoidCallback onOpenQrScanner;

  const ObsidianPagesModal({
    super.key,
    this.apiService,
    required this.currentIndex,
    required this.onSelectScreen,
    required this.onOpenQrScanner,
  });

  static void show(
    BuildContext context, {
    ApiService? apiService,
    required int currentIndex,
    required Function(int) onSelectScreen,
    required VoidCallback onOpenQrScanner,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => ObsidianPagesModal(
        apiService: apiService,
        currentIndex: currentIndex,
        onSelectScreen: onSelectScreen,
        onOpenQrScanner: onOpenQrScanner,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rawPages = [
      {
        'pageId': 'dashboard',
        'index': 0,
        'icon': Icons.dashboard_rounded,
        'name': context.tr('nav.dashboard', 'Dashboard'),
        'desc': 'Overview, event status, quick actions, & stats summary',
        'tag': 'Main',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'event-info',
        'index': 51,
        'icon': Icons.campaign_outlined,
        'name': context.tr('nav.event_info', 'Event Info'),
        'desc': 'Announcements, images and files from your admins',
        'tag': 'Main',
        'color': ObsidianUITheme.warningOrange,
      },
      {
        'pageId': 'scout',
        'index': 1,
        'icon': Icons.sports_esports_rounded,
        'name': context.tr('nav.scout', 'Scout'),
        'desc': 'Score autonomous, teleop, endgame, and driver notes',
        'tag': 'Form',
        'color': ObsidianUITheme.warningOrange,
      },
      {
        'pageId': 'pit-scout',
        'index': 2,
        'icon': Icons.build_circle_rounded,
        'name': context.tr('nav.pit-scout', 'Pit Scout'),
        'desc': 'Robot dimensions, drivetrain specs, intake, & photos',
        'tag': 'Form',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'qual-scout',
        'index': 3,
        'icon': Icons.rate_review_rounded,
        'name': context.tr('nav.qual-scout', 'Qual Scout'),
        'desc': 'Driver agility ratings, defense impact, & notes',
        'tag': 'Form',
        'color': ObsidianUITheme.successGreen,
      },
      {
        'pageId': 'prescout',
        'index': 11,
        'icon': Icons.history_edu_rounded,
        'name': context.tr('nav.prescout', 'Prescouting'),
        'desc': 'Match, pit, & qual prescouting for external events & teams',
        'tag': 'Form',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'scout-history',
        'index': 17,
        'icon': Icons.history_rounded,
        'name': context.tr('nav.scout_history', 'Scouting History'),
        'desc': 'Past scouting logs, offline entries, & sync records',
        'tag': 'Form',
        'color': ObsidianUITheme.defaultSecondaryAccent,
      },
      {
        'pageId': 'my-stats',
        'index': 59,
        'icon': Icons.insights_rounded,
        'name': context.tr('nav.my_stats', 'My Stats'),
        'desc': context.tr('mystats.short', 'Your entries, assignments and accuracy'),
        'tag': 'Form',
        'color': ObsidianUITheme.defaultSecondaryAccent,
      },
      // Listed only while the team has match predictions on (ApiService.hasPageAccess).
      {
        'pageId': 'match-predictions',
        'index': 36,
        'icon': Icons.emoji_events_rounded,
        'name': context.tr('nav.match_predictions', 'Match Predictions'),
        'desc': context.tr('pages.match_predictions_desc',
            'Pick each match winner and climb the accuracy leaderboard'),
        'tag': context.tr('pages.tag_game', 'Game'),
        'color': const Color(0xFFF5C542),
      },
      {
        'pageId': 'prediction-leaderboard',
        'index': 50,
        'icon': Icons.emoji_events_outlined,
        'name':
            context.tr('nav.prediction_leaderboard', 'Prediction Leaderboard'),
        'desc': 'Scouts ranked by how often they picked the winner',
        'tag': 'Game',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'graphs',
        'index': 4,
        'icon': Icons.bar_chart_rounded,
        'name': context.tr('nav.graphs', 'Graphs'),
        'desc': 'Data visualizations, team comparisons, & rankings',
        'tag': 'Analytics',
        'color': ObsidianUITheme.secondaryAccent,
      },
      {
        'pageId': 'analytics',
        'index': 37,
        'icon': Icons.insert_chart_rounded,
        'name': context.tr('nav.analytics', 'Analytics'),
        'desc': 'Widgets from the analytics section of the match config',
        'tag': 'Data',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'compare',
        'index': 38,
        'icon': Icons.compare_arrows_rounded,
        'name': context.tr('nav.compare', 'Compare Teams'),
        'desc': 'Compare 2 or 3 teams side by side',
        'tag': 'Data',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'custom-analytics',
        'index': 18,
        'icon': Icons.auto_graph_rounded,
        'name': context.tr('nav.custom_analytics', 'Custom Analytics'),
        'desc': 'Build custom metric queries, scatter plots, & breakdowns',
        'tag': 'Analytics',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'all-data',
        'index': 12,
        'icon': Icons.dataset_rounded,
        'name': context.tr('nav.all_data', 'All Data'),
        'desc': 'Unified inspector for pit, match, and qualitative data',
        'tag': 'Data',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'match-data',
        'index': 13,
        'icon': Icons.table_chart_rounded,
        'name': context.tr('nav.match_data', 'Match Data'),
        'desc': 'Match scouting records, robot cycle scores, & conflicts',
        'tag': 'Data',
        'color': ObsidianUITheme.warningOrange,
      },
      {
        'pageId': 'pit-data',
        'index': 14,
        'icon': Icons.engineering_rounded,
        'name': context.tr('nav.pit_data', 'Pit Data'),
        'desc': 'Robot specifications, pit coverage, & unscouted teams',
        'tag': 'Data',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'qual-data',
        'index': 15,
        'icon': Icons.insights_rounded,
        'name': context.tr('nav.qual_data', 'Qual Data'),
        'desc': 'Driver agility ratings, rankings, & match observations',
        'tag': 'Data',
        'color': ObsidianUITheme.successGreen,
      },
      {
        'pageId': 'data-validation',
        'index': 16,
        'icon': Icons.fact_check_rounded,
        'name': context.tr('nav.data_validation', 'Data Validation'),
        'desc': 'Score validation & discrepancy anomaly detection',
        'tag': 'Data',
        'color': Colors.deepOrangeAccent,
      },
      {
        'pageId': 'teams',
        'index': 8,
        'icon': Icons.groups_rounded,
        'name': context.tr('nav.teams', 'Teams'),
        'desc': 'Roster, rankings, pit specs, & team records',
        'tag': 'Data',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'rankings',
        'index': 26,
        'icon': Icons.leaderboard_rounded,
        'name': context.tr('nav.rankings', 'Rankings'),
        'desc': 'Rank teams by scouted points and outside stats',
        'tag': 'Data',
        'color': ObsidianUITheme.warningOrange,
      },
      {
        'pageId': 'projected-rankings',
        'index': 39,
        'icon': Icons.trending_up_rounded,
        'name': context.tr('nav.projected_rankings', 'Projected Rankings'),
        'desc': 'Simulated final qualification standings',
        'tag': 'Data',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'qual-rankings',
        'index': 27,
        'icon': Icons.stars_rounded,
        'name': context.tr('nav.qual_rankings', 'Qual Rankings'),
        'desc': 'Rank teams based on qualitative scouting metrics & agility',
        'tag': 'Data',
        'color': ObsidianUITheme.successGreen,
      },
      {
        'pageId': 'events',
        'index': 25,
        'icon': Icons.event_rounded,
        'name': context.tr('nav.events', 'Events'),
        'desc': 'Sync season events & manage custom event definitions',
        'tag': 'Admin',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'matches',
        'index': 9,
        'icon': Icons.event_note_rounded,
        'name': context.tr('nav.matches', 'Matches'),
        'desc': 'Qualification schedule, alliance breakdown, & scores',
        'tag': 'Data',
        'color': Colors.indigoAccent,
      },
      {
        'pageId': 'predictor',
        'index': 20,
        'icon': Icons.auto_awesome_rounded,
        'name': context.tr('nav.predictor', 'Predictor'),
        'desc': 'Head-to-head match prediction & alliance outcome simulator',
        'tag': 'Strategy',
        'color': ObsidianUITheme.warningOrange,
      },
      {
        'pageId': 'alliances',
        'index': 41,
        'icon': Icons.handshake_rounded,
        'name': context.tr('nav.alliances', 'Alliances'),
        'desc': 'Share scouting data with partner teams',
        'tag': 'Strategy',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'event-predictor',
        'index': 21,
        'icon': Icons.leaderboard_rounded,
        'name': context.tr('nav.event_predictor', 'Event Predictor'),
        'desc': 'Simulate and forecast outcomes for all scheduled matches',
        'tag': 'Strategy',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'alliance-selection',
        'index': 7,
        'icon': Icons.stars_rounded,
        'name': context.tr('nav.alliance_selection', 'Alliance Selection'),
        'desc': 'Draft board, alliance boards, picks, & strategy notes',
        'tag': 'Strategy',
        'color': Colors.pinkAccent,
      },
      {
        'pageId': 'pick-list',
        'index': 35,
        'icon': Icons.format_list_numbered_rounded,
        'name': context.tr('nav.pick_list', 'Pick List'),
        'desc': 'Ranked pick order that skips your Do Not Pick teams',
        'tag': 'Strategy',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'playoff-bracket',
        'index': 63,
        'icon': Icons.account_tree_rounded,
        'name': context.tr('nav.playoff_bracket', 'Playoff Bracket'),
        'desc': 'Double-elimination bracket with predictions',
        'tag': 'Strategy',
        'color': Colors.amber,
      },
      {
        'pageId': 'match-briefing',
        'index': 64,
        'icon': Icons.assignment_ind_rounded,
        'name': context.tr('nav.match_briefing', 'Match Briefing'),
        'desc': 'One page on your next match for the drive team',
        'tag': 'Strategy',
        'color': Colors.lightBlueAccent,
      },
      {
        'pageId': 'match-planning',
        'index': 31,
        'icon': Icons.draw_rounded,
        'name': context.tr('nav.match_planning', 'Match Planning'),
        'desc':
            'Interactive field whiteboard, robot placement, & alliance stats',
        'tag': 'Strategy',
        'color': Colors.indigoAccent,
      },
      // Non-scouting tools: listed only when enabled in Settings (ApiService.hasPageAccess).
      {
        'pageId': 'match-checklist',
        'index': 33,
        'icon': Icons.checklist_rounded,
        'name': context.tr('nav.match_checklist', 'Match Checklist'),
        'desc': context.tr('pages.match_checklist_desc',
            'Pre-match & on-the-field drive team checklists'),
        'tag': context.tr('pages.tag_non_scouting', 'Drive Team'),
        'color': ObsidianUITheme.successGreen,
      },
      {
        'pageId': 'battery-tracker',
        'index': 34,
        'icon': Icons.battery_charging_full_rounded,
        'name': context.tr('nav.battery_tracker', 'Battery Tracker'),
        'desc': context.tr('pages.battery_tracker_desc',
            'Battery rotation for each match; pit batteries stay out'),
        'tag': context.tr('pages.tag_non_scouting', 'Drive Team'),
        'color': ObsidianUITheme.successGreen,
      },
      {
        'pageId': 'chat',
        'index': 6,
        'icon': Icons.chat_bubble_outline_rounded,
        'name': context.tr('nav.chat', 'Chat'),
        'desc': 'Real-time team messaging, channels, & mentions',
        'tag': 'Social',
        'color': Colors.deepPurpleAccent,
      },
      {
        'pageId': 'banners',
        'index': 47,
        'icon': Icons.campaign_rounded,
        'name': context.tr('nav.banners', 'Banners'),
        'desc': 'Alerts pinned across the top of the app',
        'tag': 'Admin',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'admin-settings',
        'index': 10,
        'icon': Icons.tune_rounded,
        'name': context.tr('nav.admin-settings', 'Admin Settings'),
        'desc': 'Customize scouting form fields, options, & points weights',
        'tag': 'Admin',
        'color': Colors.purpleAccent,
      },
      {
        'pageId': 'default-configs',
        'index': 42,
        'icon': Icons.library_books_rounded,
        'name': context.tr('nav.default_configs', 'Default Configs'),
        'desc': 'System default form presets for FTC and FRC',
        'tag': 'Admin',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'schema-history',
        'index': 43,
        'icon': Icons.history_edu_rounded,
        'name': context.tr('nav.schema_history', 'Schema History'),
        'desc': 'Inspect and restore past form revisions',
        'tag': 'Admin',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'config-migration',
        'index': 44,
        'icon': Icons.sync_alt_rounded,
        'name': context.tr('nav.config_migration', 'Config Data Migration'),
        'desc': 'Move saved records to the current form fields',
        'tag': 'Admin',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'users',
        'index': 22,
        'icon': Icons.manage_accounts_rounded,
        'name': context.tr('nav.users', 'Users'),
        'desc': 'Manage team accounts, roles, permissions, & access',
        'tag': 'Admin',
        'color': ObsidianUITheme.defaultPrimaryAccent,
      },
      {
        'pageId': 'scouter-report',
        'index': 40,
        'icon': Icons.summarize_rounded,
        'name': context.tr('nav.scouter-report', 'Scout Report'),
        'desc': 'Contribution per scout, with CSV export',
        'tag': 'Admin',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'server-insights',
        'index': 53,
        'icon': Icons.insights_rounded,
        'name': context.tr('nav.server_insights', 'Server Insights'),
        'desc': context.tr('subtitle.server_insights',
            'Database pool, sockets, client fleet, JVM and security'),
        'tag': 'Admin',
        'color': ObsidianUITheme.successGreen,
      },
      {
        'pageId': 'cluster-management',
        'index': 23,
        'icon': Icons.hub_rounded,
        'name': context.tr('nav.cluster_management', 'Server Management'),
        'desc': 'Monitor cluster nodes, live server logs, & health metrics',
        'tag': 'Admin',
        'color': ObsidianUITheme.errorRed,
      },
      {
        'pageId': 'storage-manager',
        'index': 48,
        'icon': Icons.storage_rounded,
        'name': context.tr('nav.storage_manager', 'Storage Manager'),
        'desc': 'Database size, API caches and pruning',
        'tag': 'System',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'error-reports',
        'index': 24,
        'icon': Icons.bug_report_rounded,
        'name': context.tr('nav.error_reports', 'Error Reports'),
        'desc': 'Inspect server exceptions & client JavaScript bug reports',
        'tag': 'Admin',
        'color': ObsidianUITheme.errorRed,
      },
      {
        'pageId': 'fcm-settings',
        'index': 46,
        'icon': Icons.notifications_active_rounded,
        'name': context.tr('nav.fcm_settings', 'FCM Push Settings'),
        'desc': 'Firebase push notification credentials',
        'tag': 'System',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'load-profiler',
        'index': 52,
        'icon': Icons.speed_rounded,
        'name': context.tr('nav.load-profiler',
            context.tr('nav.load_profiler', 'Load Profiler')),
        'desc': 'Cluster load, requests/sec, live refresh and server times',
        'tag': 'Admin',
        'color': ObsidianUITheme.warningOrange,
      },
      {
        'pageId': 'settings',
        'index': 5,
        'icon': Icons.settings_suggest_rounded,
        'name': context.tr('nav.settings', 'Settings'),
        'desc': 'Manage offline storage, server IP, & account sync',
        'tag': 'System',
        'color': ObsidianUITheme.warningOrange,
      },
      {
        'pageId': 'backup',
        'index': 49,
        'icon': Icons.import_export_rounded,
        'name': context.tr('nav.backup', 'Data Sharing'),
        'desc': 'Export and import team data backups',
        'tag': 'System',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'migration',
        'index': 45,
        'icon': Icons.move_down_rounded,
        'name': context.tr('nav.migration', 'Migration'),
        'desc': 'Import an old ObsidianScout database',
        'tag': 'System',
        'color': ObsidianUITheme.primaryAccent,
      },
      {
        'pageId': 'redis-status',
        'index': 54,
        'icon': Icons.memory_rounded,
        'name': context.tr('nav.redis-status',
            context.tr('nav.redis_status', 'Redis Cache')),
        'desc': 'Cluster cache, memory auto-sizing, failover & topology',
        'tag': 'Admin',
        'color': ObsidianUITheme.errorRed,
      },
      {
        'pageId': 'contact',
        'index': 19,
        'icon': Icons.contact_support_rounded,
        'name': context.tr('nav.contact', 'Contact'),
        'desc': 'Get help, report issues, and view project info',
        'tag': 'Support',
        'color': Colors.blueGrey,
      },
      {
        'pageId': 'docs',
        'index': 55,
        'icon': Icons.menu_book_rounded,
        'name': context.tr('nav.docs', 'Docs'),
        'desc': 'Guides for every page, including the feature tour',
        'tag': 'Support',
        'color': Colors.blueGrey,
      },
      {
        'pageId': 'tutorials',
        'index': 56,
        'icon': Icons.school_rounded,
        'name': context.tr('nav.tutorials', 'Tutorials'),
        'desc': 'Step-by-step guides to each part of the app',
        'tag': 'Support',
        'color': Colors.blueGrey,
      },
      {
        'pageId': 'public-data',
        'index': 57,
        'icon': Icons.public_rounded,
        'name': context.tr('nav.public_data', 'Public Data'),
        'desc': 'Scouting data other teams chose to share',
        'tag': 'Data',
        'color': Colors.blueGrey,
      },
      {
        'pageId': 'assistant',
        'index': 58,
        'icon': Icons.auto_awesome_rounded,
        'name': context.tr('nav.assistant', 'Assistant'),
        'desc': context.tr('subtitle.assistant', 'Ask about your data'),
        'tag': 'Support',
        'color': Colors.blueGrey,
      },
      {
        'pageId': 'agent-review',
        'index': 60,
        'icon': Icons.rate_review_rounded,
        'name': context.tr('nav.agent_review', 'Assistant Reviews'),
        'desc': context.tr('subtitle.agent_review', 'Approve changes the assistant drafted'),
        'tag': 'Support',
        'color': Colors.blueGrey,
      },
      {
        'pageId': 'automations',
        'index': 61,
        'icon': Icons.bolt_rounded,
        'name': context.tr('nav.automations', 'Automations'),
        'desc': context.tr('subtitle.automations', 'Assistant tasks that run by themselves'),
        'tag': 'Support',
        'color': Colors.blueGrey,
      },
      {
        'pageId': 'assistant-features',
        'index': 62,
        'icon': Icons.checklist_rounded,
        'name': context.tr('nav.assistant_features', 'Assistant Features'),
        'desc': context.tr('subtitle.assistant_features', 'What the assistant can do'),
        'tag': 'Support',
        'color': Colors.blueGrey,
      },
    ];

    final allPages = rawPages.where((p) {
      final pageId = p['pageId'] as String;
      return apiService?.hasPageAccess(pageId) ?? true;
    }).toList();

    final canAccessQr = apiService?.hasPageAccess('qr-scanner') ?? true;

    return Material(
      color: const Color(0xF00C0F14),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(ObsidianTokens.radius)),
      child: Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.82),
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(ObsidianTokens.radius)),
          border:
              Border.all(color: ObsidianUITheme.glassBorderLight, width: 1.2),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20.0, 12.0, 20.0, 24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Modal Handle Bar
              Center(
                child: Container(
                  width: 48,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 16.0),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.widgets_rounded,
                          color: ObsidianUITheme.primaryAccent, size: 26),
                      const SizedBox(width: 10),
                      const Text(
                        'All App Pages Directory',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white),
                      ),
                    ],
                  ),
                  IconButton(
                    icon:
                        const Icon(Icons.close_rounded, color: Colors.white54),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Select any page to navigate instantly',
                style: TextStyle(
                    fontSize: 12, color: Colors.white.withValues(alpha: 0.6)),
              ),
              const SizedBox(height: 16),

              // List of Pages
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  children: [
                    ...allPages.map((page) {
                      final idx = page['index'] as int;
                      final isSelected = idx == currentIndex;
                      final color = page['color'] as Color;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10.0),
                        child: Material(
                          color: isSelected
                              ? color.withValues(alpha: 0.15)
                              : const Color(0x15FFFFFF),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                            side: BorderSide(
                              color: isSelected ? color : Colors.white10,
                              width: isSelected ? 1.5 : 1.0,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16.0, vertical: 4.0),
                            leading: Container(
                              padding: const EdgeInsets.all(10.0),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                              ),
                              child: Icon(page['icon'] as IconData,
                                  color: color, size: 22.0),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    page['name'] as String,
                                    style: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : Colors.white.withValues(alpha: 0.9),
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w600,
                                      fontSize: 15.0,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.white10,
                                    borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                                  ),
                                  child: Text(
                                    page['tag'] as String,
                                    style: TextStyle(
                                        color: color,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4.0),
                              child: Text(
                                page['desc'] as String,
                                style: const TextStyle(
                                    color: Colors.white54, fontSize: 12.0),
                              ),
                            ),
                            trailing: isSelected
                                ? Icon(Icons.check_circle_rounded,
                                    color: ObsidianUITheme.primaryAccent,
                                    size: 20)
                                : const Icon(Icons.chevron_right_rounded,
                                    color: Colors.white30, size: 20),
                            onTap: () {
                              Navigator.of(context).pop();
                              onSelectScreen(idx);
                            },
                          ),
                        ),
                      );
                    }),
                    if (canAccessQr) ...[
                      const SizedBox(height: 8),

                      // Tool: QR Scanner
                      Material(
                        color: ObsidianUITheme.defaultPrimaryAccent.withValues(alpha: 0.1),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16.0),
                          side: BorderSide(
                              color: ObsidianUITheme.defaultPrimaryAccent.withValues(alpha: 0.3),
                              width: 1.0),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16.0, vertical: 4.0),
                          leading: Container(
                            padding: const EdgeInsets.all(10.0),
                            decoration: BoxDecoration(
                              color: ObsidianUITheme.defaultPrimaryAccent.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12.0),
                            ),
                            child: const Icon(Icons.qr_code_scanner_rounded,
                                color: ObsidianUITheme.defaultPrimaryAccent, size: 22.0),
                          ),
                          title: const Text(
                            'QR & Barcode Scanner',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15.0),
                          ),
                          subtitle: const Text(
                            'Multi-code camera scanner & clipboard payload sync',
                            style: TextStyle(
                                color: Colors.white54, fontSize: 12.0),
                          ),
                          trailing: const Icon(Icons.open_in_new_rounded,
                              color: ObsidianUITheme.defaultPrimaryAccent, size: 20),
                          onTap: () {
                            Navigator.of(context).pop();
                            onOpenQrScanner();
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
