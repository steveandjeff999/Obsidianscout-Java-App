import 'schedule_import_screen.dart';
import 'package:flutter/material.dart';
import '../widgets/obsidian_page_header.dart';
import '../theme/alliance_labels.dart';
import '../theme/obsidian_tokens.dart';
import '../l10n/app_localizations.dart';
import '../models/team_match_models.dart';
import '../services/api_service.dart';
import '../services/live_refresh.dart';
import '../theme/obsidian_ui_theme.dart';
import '../theme/obsidian_responsive.dart';
import '../widgets/obsidian_glass_card.dart';

class MatchListScreen extends StatefulWidget {
  final ApiService apiService;
  final bool isVisible;
  final bool isBarsVisible;

  const MatchListScreen({
    super.key,
    required this.apiService,
    this.isVisible = true,
    this.isBarsVisible = true,
  });

  /// Set by a Match Schedule widget tap: show just that match (by match key) until the filter is cleared.
  static final ValueNotifier<String?> focusRequest = ValueNotifier<String?>(null);

  @override
  State<MatchListScreen> createState() => _MatchListScreenState();
}

class _MatchListScreenState extends State<MatchListScreen> with LiveRefresh<MatchListScreen> {
  @override
  ApiService get liveApi => widget.apiService;

  @override
  bool get liveVisible => widget.isVisible;

  @override
  Set<String> get liveTopics => const {'schedule'};

  @override
  Future<void> liveReload() => _loadMatches();

  List<MatchModel> _matches = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _filterLevel = 'all'; // 'all', 'qm', 'qf', 'sf', 'f'
  final TextEditingController _searchController = TextEditingController();

  /// Exact match key from a widget tap; null shows the whole list.
  String? _focusKey;

  @override
  void initState() {
    super.initState();
    _loadMatches();
    MatchListScreen.focusRequest.addListener(_onFocusRequest);
    _onFocusRequest();
  }

  @override
  void dispose() {
    MatchListScreen.focusRequest.removeListener(_onFocusRequest);
    _searchController.dispose();
    super.dispose();
  }

  void _onFocusRequest() {
    final key = MatchListScreen.focusRequest.value;
    if (key == null || key.isEmpty) return;
    MatchListScreen.focusRequest.value = null;
    setState(() {
      _focusKey = key;
      _filterLevel = 'all';
      _searchQuery = '';
      _searchController.clear();
    });
  }

  @override
  void didUpdateWidget(covariant MatchListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      if (_matches.isEmpty || !widget.apiService.isCacheFresh('cache_matches_all')) {
        _loadMatches();
      }
    }
  }

  Future<void> _loadMatches() async {
    // 1. Instant Cache Hydration
    final cachedEventKey = widget.apiService.currentSettings?.eventKey ?? await widget.apiService.getCachedEventKey();
    final cachedMatches = await widget.apiService.getCachedMatches(cachedEventKey);
    if (mounted && cachedMatches.isNotEmpty) {
      setState(() {
        _matches = cachedMatches;
        _isLoading = false;
      });
    }

    if (!widget.apiService.isOnline) {
      if (mounted && _isLoading) setState(() => _isLoading = false);
      return;
    }

    // 2. Background Revalidation
    try {
      final eventKey = widget.apiService.currentSettings?.eventKey ?? await widget.apiService.fetchCurrentEventKey();
      final matches = await widget.apiService.fetchMatches(eventKey);
      if (mounted) {
        setState(() {
          if (matches.isNotEmpty) {
            _matches = matches;
          } else if (_matches.isEmpty && cachedMatches.isNotEmpty) {
            _matches = cachedMatches;
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted && _isLoading) {
        setState(() {
          if (_matches.isEmpty && cachedMatches.isNotEmpty) {
            _matches = cachedMatches;
          }
          _isLoading = false;
        });
      }
    }
  }

  List<MatchModel> get _filteredMatches {
    final q = _searchQuery.toLowerCase();
    final focus = _focusKey;
    if (focus != null) return _matches.where((m) => m.matchKey == focus).toList();
    return _matches.where((m) {
      final levelOk = _filterLevel == 'all' || m.compLevel.toLowerCase() == _filterLevel;
      final searchOk = q.isEmpty ||
          m.displayLabel.toLowerCase().contains(q) ||
          m.matchKey.toLowerCase().contains(q) ||
          m.redTeams.any((t) => t.contains(q)) ||
          m.blueTeams.any((t) => t.contains(q));
      return levelOk && searchOk;
    }).toList()
      ..sort((a, b) {
        final levelOrder = {'qm': 0, 'qf': 1, 'sf': 2, 'f': 3};
        final la = levelOrder[a.compLevel.toLowerCase()] ?? 4;
        final lb = levelOrder[b.compLevel.toLowerCase()] ?? 4;
        if (la != lb) return la.compareTo(lb);
        return (a.matchNumber ?? 0).compareTo(b.matchNumber ?? 0);
      });
  }

  Color _levelColor(String compLevel) {
    switch (compLevel.toLowerCase()) {
      case 'qm':
        return ObsidianUITheme.primaryAccent;
      case 'qf':
        return ObsidianUITheme.warningOrange;
      case 'sf':
        return Colors.deepOrangeAccent;
      case 'f':
        return ObsidianUITheme.warningOrange;
      default:
        return Colors.white54;
    }
  }

  String _levelLabel(String compLevel) {
    switch (compLevel.toLowerCase()) {
      case 'qm':
        return 'QUAL';
      case 'qf':
        return 'QF';
      case 'sf':
        return 'SF';
      case 'f':
        return 'FINAL';
      default:
        return compLevel.toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);
    final surfaceColor = ObsidianUITheme.getSurfaceColor(context);
    final filtered = _filteredMatches;

    return Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOutCubic,
          height: 4.0,
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 4.0),
          child: ObsidianPageHeader(
            title: context.tr('nav.matches'),
            description: '${filtered.length} / ${_matches.length} ${context.tr("dashboard.matches")}',
            actions: [
              if (widget.apiService.isAdmin && widget.apiService.hasFeature('schedule_import'))
                IconButton(
                  icon: Icon(Icons.upload_file_rounded, color: ObsidianUITheme.getPrimaryAccent(context)),
                  tooltip: context.tr('import.button', 'Import schedule'),
                  onPressed: () async {
                    final eventKey = widget.apiService.currentSettings?.eventKey ?? await widget.apiService.fetchCurrentEventKey();
                    if (!context.mounted || eventKey == null || eventKey.isEmpty) return;
                    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
                      builder: (_) => ScheduleImportScreen(apiService: widget.apiService, eventKey: eventKey),
                    ));
                    if (saved == true) _loadMatches();
                  },
                ),
              IconButton(
                icon: Icon(Icons.refresh_rounded, color: ObsidianUITheme.getPrimaryAccent(context)),
                tooltip: context.tr('dashboard.quick_sync'),
                onPressed: _loadMatches,
              ),
            ],
          ),
        ),

        // Search + Filter
        Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 8.0),
          child: ObsidianGlassCard(
            child: Column(
              children: [
                if (_focusKey != null) ...[
                  // Opened from a Match Schedule widget row: just that match.
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InputChip(
                      label: Text(
                        _matches.where((m) => m.matchKey == _focusKey).map((m) => m.displayLabel).firstOrNull ?? _focusKey!,
                      ),
                      onDeleted: () => setState(() => _focusKey = null),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                TextField(
                  controller: _searchController,
                  style: TextStyle(color: primaryTextColor, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search by match label or team...',
                    hintStyle: TextStyle(color: secondaryTextColor, fontSize: 13),
                    prefixIcon: Icon(Icons.search_rounded, color: ObsidianUITheme.secondaryAccent, size: 20),
                    filled: true,
                    fillColor: surfaceColor,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                      borderSide: BorderSide(color: ObsidianUITheme.secondaryAccent),
                    ),
                  ),
                  onChanged: (v) => setState(() {
                    _searchQuery = v;
                    _focusKey = null;
                  }),
                ),
                const SizedBox(height: 10),
                // Level filter chips
                SingleChildScrollView(
                  physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Text('Level: ', style: TextStyle(fontSize: 12, color: secondaryTextColor)),
                      const SizedBox(width: 6),
                      for (final entry in [
                        ('all', 'All'),
                        ('qm', 'Qualifications'),
                        ('qf', 'Quarterfinals'),
                        ('sf', 'Semifinals'),
                        ('f', 'Finals'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(entry.$2),
                            selected: _filterLevel == entry.$1,
                            selectedColor: ObsidianUITheme.secondaryAccent,
                            backgroundColor: ObsidianUITheme.isDark(context) ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                            labelStyle: TextStyle(
                              fontSize: 12,
                              color: _filterLevel == entry.$1 ? Colors.white : secondaryTextColor,
                              fontWeight: _filterLevel == entry.$1 ? FontWeight.bold : FontWeight.normal,
                            ),
                            onSelected: (_) => setState(() => _filterLevel = entry.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // Match list
        Expanded(
          child: _isLoading
              ? Center(child: CircularProgressIndicator(color: ObsidianUITheme.secondaryAccent))
              : filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.sports_esports_outlined, size: 56, color: Colors.white24),
                          const SizedBox(height: 12),
                          Text(
                            _searchQuery.isEmpty && _filterLevel == 'all'
                                ? 'No matches loaded'
                                : 'No matches match your filter',
                            style: TextStyle(color: secondaryTextColor, fontSize: 15),
                          ),
                        ],
                      ),
                    )
                  : Builder(
                      builder: (context) {
                        final isDesktop = ObsidianResponsive.isDesktop(context, overrideMode: widget.apiService.uiMode);
                        if (isDesktop) {
                          return GridView.builder(
                            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                            padding: EdgeInsets.fromLTRB(16, 4, 16, widget.isBarsVisible ? 100.0 : 20.0),
                            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 460.0,
                              mainAxisExtent: 150.0,
                              crossAxisSpacing: 12.0,
                              mainAxisSpacing: 12.0,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (context, i) => _buildMatchCard(context, filtered[i]),
                          );
                        }
                        return ListView.builder(
                          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                          padding: EdgeInsets.fromLTRB(16, 4, 16, widget.isBarsVisible ? 100.0 : 20.0),
                          itemCount: filtered.length,
                          itemBuilder: (context, i) => _buildMatchCard(context, filtered[i]),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildMatchCard(BuildContext context, MatchModel match) {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final levelColor = _levelColor(match.compLevel);
    final displayTime = (match.predictedStart ?? match.scheduledStart)?.toLocal();
    final timeStr = displayTime != null
        ? MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(displayTime))
        : null;
    final offsetMin = match.scheduleOffsetSeconds != null && match.scheduleOffsetSeconds!.abs() >= 60
        ? (match.scheduleOffsetSeconds! / 60).round()
        : null;

    return ObsidianGlassCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(14.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Match label + level badge
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: levelColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                  border: Border.all(color: levelColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  _levelLabel(match.compLevel),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: levelColor,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  match.displayLabel,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: primaryTextColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (timeStr != null) ...[
                Icon(Icons.schedule_rounded, size: 13, color: secondaryTextColor),
                const SizedBox(width: 4),
                Text(
                  offsetMin != null
                      ? '$timeStr (${offsetMin > 0 ? '+' : ''}${offsetMin}m)'
                      : timeStr,
                  style: TextStyle(fontSize: 12, color: secondaryTextColor),
                ),
                const SizedBox(width: 10),
              ],
              Text(
                '#${match.matchNumber ?? '–'}',
                style: TextStyle(fontSize: 13, color: secondaryTextColor),
              ),
            ],
          ),
          if (match.redTeams.isNotEmpty || match.blueTeams.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                // Red alliance
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final tokens = ObsidianTokens.of(context);
                      final showPatterns = ObsidianTokens.showColorblindPatterns;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (showPatterns)
                                Icon(Icons.square_rounded, size: 10, color: tokens.allianceRed)
                              else
                                Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: tokens.allianceRed)),
                              const SizedBox(width: 4),
                              Text(
                                allianceLabel(context, red: true),
                                style: TextStyle(fontSize: 10, color: tokens.allianceRed, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: match.redTeams
                                .map((t) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: tokens.allianceRedSurface,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: tokens.allianceRed.withValues(alpha: showPatterns ? 0.85 : 0.4),
                                          width: showPatterns ? 1.4 : 1.0,
                                        ),
                                      ),
                                      child: Text(t, style: TextStyle(fontSize: 12, color: tokens.allianceRed, fontWeight: FontWeight.bold)),
                                    ))
                                .toList(),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Container(width: 1, height: 36, color: ObsidianUITheme.getBorderColor(context)),
                const SizedBox(width: 12),
                // Blue alliance
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final tokens = ObsidianTokens.of(context);
                      final showPatterns = ObsidianTokens.showColorblindPatterns;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: tokens.allianceBlue)),
                              const SizedBox(width: 4),
                              Text(
                                allianceLabel(context, red: false),
                                style: TextStyle(fontSize: 10, color: tokens.allianceBlue, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            children: match.blueTeams
                                .map((t) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: tokens.allianceBlueSurface,
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color: tokens.allianceBlue.withValues(alpha: showPatterns ? 0.85 : 0.4),
                                          width: showPatterns ? 1.4 : 1.0,
                                        ),
                                      ),
                                      child: Text(t, style: TextStyle(fontSize: 12, color: tokens.allianceBlue, fontWeight: FontWeight.bold)),
                                    ))
                                .toList(),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
