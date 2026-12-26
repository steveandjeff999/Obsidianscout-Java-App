import 'pinned_reorder_sheet.dart';
import 'package:flutter/material.dart';
import '../theme/obsidian_tokens.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_nav_search.dart';
import 'obsidian_user_avatar.dart';

class ObsidianNavigationDrawer extends StatefulWidget {
  final ApiService apiService;
  final int currentIndex;
  final Function(int) onSelectScreen;
  final VoidCallback onOpenQrScanner;
  final VoidCallback onLogout;

  /// Opens the account switcher; the header is tappable when set.
  final VoidCallback? onOpenAccounts;

  const ObsidianNavigationDrawer({
    super.key,
    required this.apiService,
    required this.currentIndex,
    required this.onSelectScreen,
    required this.onOpenQrScanner,
    required this.onLogout,
    this.onOpenAccounts,
  });

  @override
  State<ObsidianNavigationDrawer> createState() =>
      _ObsidianNavigationDrawerState();
}

class _ObsidianNavigationDrawerState extends State<ObsidianNavigationDrawer> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';

  @override
  void initState() {
    super.initState();
    widget.apiService.pinnedPagesNotifier.addListener(_onPinsChanged);
    widget.apiService.loadPinnedPages();
  }

  void _onPinsChanged() {
    if (mounted) setState(() {});
  }

  /// Long-press a page to pin it to the top of the menu (#17), or to unpin it.
  Future<void> _togglePin(Map<String, dynamic> item) async {
    final pageId = item['pageId'] as String?;
    if (pageId == null || item['isAction'] == true) return;
    final wasPinned = widget.apiService.isPagePinned(pageId);
    final ok = await widget.apiService.togglePinnedPage(pageId);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(!ok
          ? context.tr('pins.limit', 'You can pin up to 8 pages. Unpin one first.')
          : (wasPinned ? context.tr('pins.unpinned', 'Unpinned') : context.tr('pins.pinned', 'Pinned to the top of the menu'))),
      duration: const Duration(seconds: 2),
    ));
  }

  @override
  void dispose() {
    widget.apiService.pinnedPagesNotifier.removeListener(_onPinsChanged);
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _openItem(Map<String, dynamic> item) {
    Navigator.of(context).pop();
    if (item['isAction'] == true) {
      final action = item['action'] as VoidCallback?;
      action?.call();
    } else if (item['index'] is int) {
      widget.onSelectScreen(item['index'] as int);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apiService = widget.apiService;
    final currentIndex = widget.currentIndex;
    final onOpenQrScanner = widget.onOpenQrScanner;
    final onLogout = widget.onLogout;
    final onOpenAccounts = widget.onOpenAccounts;
    final isSearching = _query.trim().isNotEmpty;

    final isDark = ObsidianUITheme.isDark(context);
    final drawerBg = isDark
        ? ObsidianUITheme.getSurfaceColor(context)
        : ObsidianUITheme.getSurfaceColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);
    final headerTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final sectionLabelColor = ObsidianUITheme.getSecondaryTextColor(context);
    final primaryAccent = ObsidianUITheme.getPrimaryAccent(context);

    final user = apiService.currentUser;
    final username = user?.username.isNotEmpty == true
        ? user!.username
        : (apiService.savedUsername.isNotEmpty
            ? apiService.savedUsername
            : 'Scout Operator');
    final roleLabel = user?.roleDisplayLabel ??
        (apiService.currentUserRole == 'SUPERADMIN' ? 'Site Admin' : 'Scout');
    final program = apiService.currentProgram;
    final avatarBgColor = ObsidianUserAvatar.getAvatarBgColor(username);

    // Define navigation sections matching the website structure
    final sections = [
      {
        'titleKey': null, // Top-level standalone item
        'items': [
          {
            'pageId': 'dashboard',
            'index': 0,
            'icon': Icons.dashboard_rounded,
            'labelKey': 'nav.dashboard',
            'subKey': 'subtitle.dashboard',
          },
          {
            'pageId': 'event-info',
            'index': 51,
            'icon': Icons.campaign_outlined,
            'labelKey': 'nav.event_info',
            'subKey': 'event_info.subtitle',
          },
        ],
      },
      {
        'titleKey': 'sidebar.section.scouting',
        'items': [
          {
            // Shown only while the team has match predictions on (see ApiService.hasPageAccess).
            'pageId': 'match-predictions',
            'index': 36,
            'icon': Icons.emoji_events_rounded,
            'labelKey': 'nav.match_predictions',
            'subKey': 'subtitle.match_predictions',
          },
          {
            'pageId': 'my-assignments',
            'index': 29,
            'icon': Icons.assignment_ind_rounded,
            'labelKey': 'nav.my_assignments',
            'subKey': 'subtitle.my_assignments',
          },
          {
            'pageId': 'my-stats',
            'index': 59,
            'icon': Icons.insights_rounded,
            'labelKey': 'nav.my_stats',
            'subKey': 'mystats.notice',
          },
          {
            'pageId': 'pit-scout',
            'index': 2,
            'icon': Icons.build_circle_rounded,
            'labelKey': 'nav.pit_scout',
            'subKey': 'subtitle.pit_scout',
          },
          {
            'pageId': 'prediction-leaderboard',
            'index': 50,
            'icon': Icons.emoji_events_outlined,
            'labelKey': 'nav.prediction_leaderboard',
            'subKey': 'leaderboard.notice',
          },
          {
            'pageId': 'prescout',
            'index': 11,
            'icon': Icons.history_edu_rounded,
            'labelKey': 'nav.prescout',
            'subKey': 'subtitle.prescout',
          },
          {
            'pageId': 'qr-scanner',
            'isAction': true,
            'action': onOpenQrScanner,
            'icon': Icons.qr_code_scanner_rounded,
            'labelKey': 'scanner.title',
            'subKey': 'scanner.scan_qr',
          },
          {
            'pageId': 'qual-scout',
            'index': 3,
            'icon': Icons.rate_review_rounded,
            'labelKey': 'nav.qual_scout',
            'subKey': 'subtitle.qual_scout',
          },
          {
            'pageId': 'scout',
            'index': 1,
            'icon': Icons.sports_esports_rounded,
            'labelKey': 'nav.match_scout',
            'subKey': 'subtitle.match_scout',
          },
          {
            'pageId': 'scout-history',
            'index': 17,
            'icon': Icons.history_rounded,
            'labelKey': 'nav.scout_history',
            'subKey': 'subtitle.scout_history',
          },
        ],
      },
      {
        'titleKey': 'sidebar.section.data',
        'items': [
          {
            'pageId': 'all-data',
            'index': 12,
            'icon': Icons.dataset_rounded,
            'labelKey': 'nav.all-data',
            'subKey': 'subtitle.all-data',
          },
          {
            'pageId': 'analytics',
            'index': 37,
            'icon': Icons.insert_chart_rounded,
            'labelKey': 'nav.analytics',
            'subKey': 'analytics.notice',
          },
          {
            'pageId': 'compare',
            'index': 38,
            'icon': Icons.compare_arrows_rounded,
            'labelKey': 'nav.compare',
            'subKey': 'compare.notice',
          },
          {
            'pageId': 'custom-analytics',
            'index': 18,
            'icon': Icons.auto_graph_rounded,
            'labelKey': 'nav.custom_analytics',
            'subKey': 'subtitle.custom_analytics',
          },
          {
            'pageId': 'data-validation',
            'index': 16,
            'icon': Icons.fact_check_rounded,
            'labelKey': 'nav.data-validation',
            'subKey': 'subtitle.data-validation',
          },
          {
            'pageId': 'graphs',
            'index': 4,
            'icon': Icons.bar_chart_rounded,
            'labelKey': 'nav.graphs',
            'subKey': 'subtitle.graphs',
          },
          {
            'pageId': 'match-data',
            'index': 13,
            'icon': Icons.table_chart_rounded,
            'labelKey': 'nav.match-data',
            'subKey': 'subtitle.match-data',
          },
          {
            'pageId': 'matches',
            'index': 9,
            'icon': Icons.event_note_rounded,
            'labelKey': 'nav.matches',
            'subKey': 'subtitle.matches',
          },
          {
            'pageId': 'pit-data',
            'index': 14,
            'icon': Icons.engineering_rounded,
            'labelKey': 'nav.pit-data',
            'subKey': 'subtitle.pit-data',
          },
          {
            'pageId': 'projected-rankings',
            'index': 39,
            'icon': Icons.trending_up_rounded,
            'labelKey': 'nav.projected_rankings',
            'subKey': 'projected.notice',
          },
          {
            'pageId': 'qual-data',
            'index': 15,
            'icon': Icons.insights_rounded,
            'labelKey': 'nav.qual-data',
            'subKey': 'subtitle.qual-data',
          },
          {
            'pageId': 'qual-rankings',
            'index': 27,
            'icon': Icons.stars_rounded,
            'labelKey': 'nav.qual_rankings',
            'subKey': 'qual_rankings.notice',
          },
          {
            'pageId': 'rankings',
            'index': 26,
            'icon': Icons.leaderboard_rounded,
            'labelKey': 'nav.rankings',
            'subKey': 'rankings.notice',
          },
          {
            'pageId': 'teams',
            'index': 8,
            'icon': Icons.groups_rounded,
            'labelKey': 'nav.teams',
            'subKey': 'subtitle.teams',
          },
        ],
      },
      {
        'titleKey': 'sidebar.section.strategy',
        'items': [
          {
            'pageId': 'alliance-selection',
            'index': 7,
            'icon': Icons.stars_rounded,
            'labelKey': 'nav.alliance_selection',
            'subKey': 'subtitle.alliance_selection',
          },
          {
            'pageId': 'alliances',
            'index': 41,
            'icon': Icons.handshake_rounded,
            'labelKey': 'nav.alliances',
            'subKey': 'alliances.create_alliances_with_partner_',
          },
          {
            'pageId': 'event-predictor',
            'index': 21,
            'icon': Icons.leaderboard_rounded,
            'labelKey': 'nav.event_predictor',
            'subKey': 'subtitle.event_predictor',
          },
          {
            'pageId': 'match-briefing',
            'index': 64,
            'icon': Icons.assignment_ind_rounded,
            'labelKey': 'nav.match_briefing',
            'subKey': 'subtitle.match_briefing',
          },
          {
            'pageId': 'match-planning',
            'index': 31,
            'icon': Icons.draw_rounded,
            'labelKey': 'nav.match_planning',
            'subKey': 'subtitle.match_planning',
          },
          {
            'pageId': 'pick-list',
            'index': 35,
            'icon': Icons.format_list_numbered_rounded,
            'labelKey': 'nav.pick_list',
            'subKey': 'subtitle.pick_list',
          },
          {
            'pageId': 'playoff-bracket',
            'index': 63,
            'icon': Icons.account_tree_rounded,
            'labelKey': 'nav.playoff_bracket',
            'subKey': 'subtitle.playoff_bracket',
          },
          {
            'pageId': 'predictor',
            'index': 20,
            'icon': Icons.auto_awesome_rounded,
            'labelKey': 'nav.predictor',
            'subKey': 'subtitle.predictor',
          },
        ],
      },
      {
        // Shown only when Settings > Non-Scouting Tools is on (see ApiService.hasPageAccess).
        'titleKey': 'sidebar.section.non_scouting',
        'items': [
          {
            'pageId': 'battery-tracker',
            'index': 34,
            'icon': Icons.battery_charging_full_rounded,
            'labelKey': 'nav.battery_tracker',
            'subKey': 'subtitle.battery_tracker',
          },
          {
            'pageId': 'match-checklist',
            'index': 33,
            'icon': Icons.checklist_rounded,
            'labelKey': 'nav.match_checklist',
            'subKey': 'subtitle.match_checklist',
          },
        ],
      },
      {
        'titleKey': 'sidebar.section.admin',
        'items': [
          {
            'pageId': 'admin-settings',
            'index': 10,
            'icon': Icons.tune_rounded,
            'labelKey': 'nav.config_editor',
            'subKey': 'subtitle.config_editor',
          },
          {
            'pageId': 'banners',
            'index': 47,
            'icon': Icons.campaign_rounded,
            'labelKey': 'nav.banners',
            'subKey': 'banners.subtitle',
          },
          {
            'pageId': 'chat',
            'index': 6,
            'icon': Icons.chat_bubble_outline_rounded,
            'labelKey': 'nav.team_chat',
            'subKey': 'subtitle.chat',
          },
          {
            'pageId': 'config-migration',
            'index': 44,
            'icon': Icons.sync_alt_rounded,
            'labelKey': 'nav.config_migration',
            'subKey': 'subtitle.config_migration',
          },
          {
            'pageId': 'contact',
            'index': 19,
            'icon': Icons.contact_support_rounded,
            'labelKey': 'nav.contact',
            'subKey': 'subtitle.contact',
          },
          {
            'pageId': 'docs',
            'index': 55,
            'icon': Icons.menu_book_rounded,
            'labelKey': 'nav.docs',
            'subKey': 'subtitle.docs',
          },
          {
            'pageId': 'tutorials',
            'index': 56,
            'icon': Icons.school_rounded,
            'labelKey': 'nav.tutorials',
            'subKey': 'subtitle.tutorials',
          },
          {
            'pageId': 'public-data',
            'index': 57,
            'icon': Icons.public_rounded,
            'labelKey': 'nav.public_data',
            'subKey': 'subtitle.public_data',
          },
          {
            'pageId': 'assistant',
            'index': 58,
            'icon': Icons.auto_awesome_rounded,
            'labelKey': 'nav.assistant',
            'subKey': 'subtitle.assistant',
          },
          {
            'pageId': 'agent-review',
            'index': 60,
            'icon': Icons.rate_review_rounded,
            'labelKey': 'nav.agent_review',
            'subKey': 'subtitle.agent_review',
          },
          {
            'pageId': 'automations',
            'index': 61,
            'icon': Icons.bolt_rounded,
            'labelKey': 'nav.automations',
            'subKey': 'subtitle.automations',
          },
          {
            'pageId': 'assistant-features',
            'index': 62,
            'icon': Icons.checklist_rounded,
            'labelKey': 'nav.assistant_features',
            'subKey': 'subtitle.assistant_features',
          },
          {
            'pageId': 'backup',
            'index': 49,
            'icon': Icons.import_export_rounded,
            'labelKey': 'nav.backup',
            'subKey': 'subtitle.backup',
          },
          {
            'pageId': 'default-configs',
            'index': 42,
            'icon': Icons.library_books_rounded,
            'labelKey': 'nav.default_configs',
            'subKey': 'subtitle.default_configs',
          },
          {
            'pageId': 'error-reports',
            'index': 24,
            'icon': Icons.bug_report_rounded,
            'labelKey': 'nav.error_reports',
            'subKey': 'subtitle.error_reports',
          },
          {
            'pageId': 'events',
            'index': 25,
            'icon': Icons.event_rounded,
            'labelKey': 'events.title',
            'subKey': 'events.notice',
          },
          {
            'pageId': 'fcm-settings',
            'index': 46,
            'icon': Icons.notifications_active_rounded,
            'labelKey': 'nav.fcm_settings',
            'subKey': 'subtitle.fcm_settings',
          },
          {
            'pageId': 'load-profiler',
            'index': 52,
            'icon': Icons.speed_rounded,
            'labelKey': 'nav.load_profiler',
            'subKey': 'subtitle.load_profiler',
          },
          {
            'pageId': 'migration',
            'index': 45,
            'icon': Icons.move_down_rounded,
            'labelKey': 'nav.migration',
            'subKey': 'migration.notice',
          },
          {
            'pageId': 'redis-status',
            'index': 54,
            'icon': Icons.memory_rounded,
            'labelKey': 'nav.redis_status',
            'subKey': 'subtitle.redis_status',
          },
          {
            'pageId': 'schema-history',
            'index': 43,
            'icon': Icons.history_edu_rounded,
            'labelKey': 'nav.schema_history',
            'subKey': 'subtitle.schema_history',
          },
          {
            'pageId': 'scout-assignments',
            'index': 30,
            'icon': Icons.assignment_rounded,
            'labelKey': 'nav.scout_assignments',
            'subKey': 'subtitle.scout_assignments',
          },
          {
            'pageId': 'scouter-report',
            'index': 40,
            'icon': Icons.summarize_rounded,
            'labelKey': 'nav.scouter-report',
            'subKey': 'scouter-report.notice',
          },
          {
            'pageId': 'server-insights',
            'index': 53,
            'icon': Icons.insights_rounded,
            'labelKey': 'nav.server_insights',
            'subKey': 'subtitle.server_insights',
          },
          {
            'pageId': 'cluster-management',
            'index': 23,
            'icon': Icons.hub_rounded,
            'labelKey': 'nav.cluster_management',
            'subKey': 'subtitle.cluster_management',
          },
          {
            'pageId': 'settings',
            'index': 5,
            'icon': Icons.settings_suggest_rounded,
            'labelKey': 'nav.settings_cache',
            'subKey': 'subtitle.settings',
          },
          {
            'pageId': 'shared-links',
            'index': 32,
            'icon': Icons.share_rounded,
            'labelKey': 'nav.shared_links',
            'subKey': 'subtitle.shared_links',
          },
          {
            'pageId': 'storage-manager',
            'index': 48,
            'icon': Icons.storage_rounded,
            'labelKey': 'nav.storage_manager',
            'subKey': 'subtitle.storage_manager',
          },
          {
            'pageId': 'theme-editor',
            'index': 28,
            'icon': Icons.palette_rounded,
            'labelKey': 'nav.theme_editor',
            'subKey': 'subtitle.theme_editor',
          },
          {
            'pageId': 'users',
            'index': 22,
            'icon': Icons.manage_accounts_rounded,
            'labelKey': 'nav.users',
            'subKey': 'subtitle.users',
          },
        ],
      },
    ];

    // Pages the user can open, narrowed by the search box when it has text.
    final visibleSections = sections
        .map((section) => {
              'titleKey': section['titleKey'],
              'items': (section['items'] as List<Map<String, dynamic>>)
                  .where((item) =>
                      apiService.hasPageAccess(item['pageId'] as String) &&
                      navItemMatchesQuery(context, item, _query))
                  .toList(),
            })
        .where((section) => (section['items'] as List).isNotEmpty)
        .toList();
    // Pinned group (#17) at the top: copies of the user's pinned pages they can open, in their order.
    if (!isSearching) {
      final byId = <String, Map<String, dynamic>>{
        for (final section in visibleSections)
          for (final item in section['items'] as List<Map<String, dynamic>>)
            if (item['isAction'] != true) item['pageId'] as String: item,
      };
      final pinned = apiService.pinnedPagesNotifier.value
          .where(byId.containsKey)
          .map((id) => {...byId[id]!, 'pinnedCopy': true})
          .toList();
      if (pinned.isNotEmpty) {
        visibleSections.insert(0, {'titleKey': 'pins.section', 'items': pinned});
      }
    }
    final matches = visibleSections
        .expand((s) => s['items'] as List<Map<String, dynamic>>)
        .toList();

    return Drawer(
      backgroundColor: drawerBg,
      child: Column(
        children: [
          // Drawer Header (tap to switch or add accounts)
          InkWell(
            onTap: onOpenAccounts,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20.0, 56.0, 20.0, 20.0),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: borderColor)),
              ),
              child: Row(
                children: [
                  // User Avatar with deterministic color or profile picture
                  ObsidianUserAvatar(
                    profilePicture: user?.profilePicture,
                    username: username,
                    size: 48,
                    serverUrl: apiService.currentServerUrl,
                    boxShadow: [
                      BoxShadow(
                        color: avatarBgColor.withValues(alpha: 0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          program.isNotEmpty
                              ? 'ObsidianScout $program'
                              : 'ObsidianScout',
                          style: ObsidianTokens.serif(
                            base: TextStyle(color: headerTextColor),
                            size: 18,
                            weight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                username,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isDark
                                      ? Colors.white70
                                      : const Color(0xFF6E6B64),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: primaryAccent.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: primaryAccent.withValues(alpha: 0.4),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                roleLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: primaryAccent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (onOpenAccounts != null)
                    Icon(Icons.unfold_more_rounded,
                        size: 20, color: sectionLabelColor),
                ],
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(12.0, 12.0, 12.0, 0.0),
            child: ObsidianNavSearchField(
              controller: _searchController,
              focusNode: _searchFocus,
              onChanged: (value) => setState(() => _query = value),
              onSubmitted: () {
                if (matches.isNotEmpty) _openItem(matches.first);
              },
            ),
          ),

          // Menu Items List
          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics()),
              padding:
                  const EdgeInsets.symmetric(vertical: 12.0, horizontal: 12.0),
              children: [
                if (isSearching && matches.isEmpty)
                  const ObsidianNavSearchEmpty(),
                ...visibleSections.expand((section) {
                  final visibleItems =
                      section['items'] as List<Map<String, dynamic>>;
                  final titleKey = section['titleKey'] as String?;

                  return [
                    if (titleKey != null) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Divider(color: borderColor),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(
                            left: 12.0, bottom: 6.0, top: 4.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                context.tr(titleKey),
                                style: TextStyle(
                                  color: sectionLabelColor,
                                  fontSize: 12.0,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                            // Reorder pinned pages (#17).
                            if (titleKey == 'pins.section' && visibleItems.length > 1)
                              IconButton(
                                tooltip: context.tr('pins.reorder', 'Reorder pinned pages'),
                                visualDensity: VisualDensity.compact,
                                iconSize: 18,
                                icon: Icon(Icons.swap_vert_rounded, color: sectionLabelColor),
                                onPressed: () => showPinnedReorderSheet(context, widget.apiService, visibleItems),
                              ),
                          ],
                        ),
                      ),
                    ],
                    ...visibleItems.map((item) {
                      final isAction = item['isAction'] == true;
                      final idx = item['index'] as int?;
                      final isSelected = !isAction && idx == currentIndex;
                      final tokens = ObsidianTokens.of(context);
                      final unselectedItemColor = tokens.muted;
                      final unselectedIconColor = tokens.muted;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.5),
                        child: Material(
                          color: isSelected
                              ? primaryAccent.withValues(alpha: isDark ? 0.15 : 0.10)
                              : Colors.transparent,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(ObsidianTokens.radiusSm),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            dense: true,
                            leading: Icon(
                              item['icon'] as IconData,
                              color: isSelected
                                  ? primaryAccent
                                  : unselectedIconColor,
                              size: 22.0,
                            ),
                            title: Text(
                              context.tr(item['labelKey'] as String),
                              style: TextStyle(
                                color: isSelected
                                    ? primaryAccent
                                    : unselectedItemColor,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                fontSize: 13.5,
                              ),
                            ),
                            subtitle: Text(
                              context.tr(item['subKey'] as String),
                              style: TextStyle(
                                  color: sectionLabelColor, fontSize: 11.0),
                            ),
                            trailing: isSelected && item['pinnedCopy'] != true
                                ? Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: primaryAccent,
                                    ),
                                  )
                                : (item['pinnedCopy'] == true
                                    ? Icon(Icons.push_pin_rounded, size: 14, color: sectionLabelColor)
                                    : null),
                            onTap: () => _openItem(item),
                            onLongPress: () => _togglePin(item),
                          ),
                        ),
                      );
                    }),
                  ];
                }),
                if (!isSearching) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Divider(color: borderColor),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 12.0, bottom: 8.0),
                    child: Text(
                      'Preferences',
                      style: TextStyle(
                        color: sectionLabelColor,
                        fontSize: 12.0,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  ValueListenableBuilder<ObsidianThemeMode>(
                    valueListenable: apiService.obsidianThemeModeNotifier,
                    builder: (ctx, mode, _) {
                      final accent = ObsidianUITheme.getPrimaryAccent(ctx);
                      final iconColor = switch (mode) {
                        ObsidianThemeMode.defaultTheme => ObsidianTokens.defaultDark.accent2,
                        ObsidianThemeMode.dark => ObsidianUITheme.defaultPrimaryAccent,
                        ObsidianThemeMode.light => ObsidianUITheme.warningOrange,
                        ObsidianThemeMode.system => accent,
                      };
                      return ListTile(
                        dense: true,
                        leading: Icon(mode.icon, color: iconColor, size: 22),
                        title: Text(
                          'Theme: ${mode.displayLabel}',
                          style: TextStyle(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.9)
                                : const Color(0xFF25252B),
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Text(
                          'Tap to switch to ${mode.nextToggleMode.displayLabel}',
                          style: TextStyle(color: sectionLabelColor, fontSize: 11),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                            border: Border.all(color: accent.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            mode.displayLabel,
                            style: TextStyle(
                              color: accent,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        onTap: () => apiService.cycleThemeMode(),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),

          // Footer Sign Out & Server info
          Container(
            padding: const EdgeInsets.all(14.0),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: borderColor)),
            ),
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.logout_rounded,
                  color: ObsidianUITheme.errorRed),
              title: const Text(
                'Sign Out',
                style: TextStyle(
                    color: ObsidianUITheme.errorRed,
                    fontWeight: FontWeight.bold,
                    fontSize: 14),
              ),
              trailing: Text(
                'ObsidianScout Mobile',
                style: TextStyle(color: sectionLabelColor, fontSize: 10),
              ),
              onTap: () {
                Navigator.of(context).pop();
                onLogout();
              },
            ),
          ),
        ],
      ),
    );
  }
}
