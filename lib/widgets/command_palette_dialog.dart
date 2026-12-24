import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/app_localizations.dart';
import '../models/team_match_models.dart';
import '../screens/team_details_screen.dart';
import '../services/api_service.dart';
import '../services/team_avatar_service.dart';
import '../shell/shell_screen_registry.dart';
import '../theme/obsidian_tokens.dart';
import 'obsidian_nav_search.dart';
import 'team_avatar.dart';

/// Global Command Palette (Ctrl+K / Cmd+K) mirrored from website `js/components/command-palette.js`.
/// Searches pages, cached teams (with official avatars), cached matches, and quick actions.
class CommandPaletteDialog extends StatefulWidget {
  final ApiService apiService;
  final void Function(int screenIndex) onNavigateScreen;
  final VoidCallback onOpenQrScanner;

  const CommandPaletteDialog({
    super.key,
    required this.apiService,
    required this.onNavigateScreen,
    required this.onOpenQrScanner,
  });

  static Future<void> show(
    BuildContext context, {
    required ApiService apiService,
    required void Function(int screenIndex) onNavigateScreen,
    required VoidCallback onOpenQrScanner,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.56),
      builder: (_) => CommandPaletteDialog(
        apiService: apiService,
        onNavigateScreen: onNavigateScreen,
        onOpenQrScanner: onOpenQrScanner,
      ),
    );
  }

  @override
  State<CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandItem {
  final String id;
  final String group;
  final String type;
  final String title;
  final String subtitle;
  final IconData icon;
  final int? teamNumber;
  final VoidCallback action;

  const _CommandItem({
    required this.id,
    required this.group,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.action,
    this.teamNumber,
  });
}

class _CommandPaletteDialogState extends State<CommandPaletteDialog> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  int _selectedIndex = 0;
  String _eventKey = '';
  List<TeamModel> _teams = const [];
  List<MatchModel> _matches = const [];

  @override
  void initState() {
    super.initState();
    _loadEventData();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadEventData() async {
    final ek = widget.apiService.currentSettings?.eventKey ??
        await widget.apiService.getCachedEventKey() ??
        '';
    final teams = await widget.apiService.getCachedTeams(ek);
    final matches = await widget.apiService.getCachedMatches(ek);
    if (ek.isNotEmpty) {
      TeamAvatarService.instance.loadEventAvatars(widget.apiService, ek);
    }
    if (!mounted) return;
    setState(() {
      _eventKey = ek;
      _teams = teams;
      _matches = matches;
    });
  }

  List<_CommandItem> _collectPages(BuildContext context) {
    final pages = <_CommandItem>[];
    for (var i = 0; i < ShellScreenRegistry.screenCount; i++) {
      final pageId = ShellScreenRegistry.getPageIdForIndex(i);
      if (pageId.isEmpty || !widget.apiService.hasPageAccess(pageId)) continue;
      final label = _humanizePageId(pageId);
      pages.add(_CommandItem(
        id: 'page:$pageId',
        group: 'Pages',
        type: 'page',
        title: label,
        subtitle: pageId,
        icon: Icons.arrow_forward_rounded,
        action: () => widget.onNavigateScreen(i),
      ));
    }
    return pages;
  }

  String _humanizePageId(String pageId) {
    return pageId
        .split('-')
        .where((s) => s.isNotEmpty)
        .map((s) => s[0].toUpperCase() + s.substring(1))
        .join(' ');
  }

  List<_CommandItem> _collectActions(BuildContext context) {
    final actions = <_CommandItem>[];
    if (!ObsidianTokens.isPoster) {
      actions.add(_CommandItem(
        id: 'action:toggle-theme',
        group: 'Actions',
        type: 'action',
        title: 'Cycle Color Theme',
        subtitle: 'Switch between available appearance modes',
        icon: Icons.contrast_rounded,
        action: () => widget.apiService.cycleThemeMode(),
      ));
    }
    actions.addAll([
      _CommandItem(
        id: 'action:scout',
        group: 'Actions',
        type: 'action',
        title: 'Scout a Match',
        subtitle: 'Open match scouting form',
        icon: Icons.edit_note_rounded,
        action: () => widget.onNavigateScreen(1),
      ),
      _CommandItem(
        id: 'action:qr',
        group: 'Actions',
        type: 'action',
        title: 'Scan QR / JAB Code',
        subtitle: 'Import offline scouting entries',
        icon: Icons.qr_code_scanner_rounded,
        action: widget.onOpenQrScanner,
      ),
      _CommandItem(
        id: 'action:sync',
        group: 'Actions',
        type: 'action',
        title: 'Sync Offline Queue Now',
        subtitle: 'Upload any pending offline scouting entries',
        icon: Icons.sync_rounded,
        action: () => widget.apiService.syncOutbox(),
      ),
    ]);
    return actions;
  }

  List<_CommandItem> _buildResults(BuildContext context) {
    final query = _controller.text.trim().toLowerCase();
    final tokens = query.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    final pages = _collectPages(context);
    final actions = _collectActions(context);

    if (tokens.isEmpty) {
      return [
        ...actions,
        ...pages.take(8),
      ];
    }

    final scored = <({int score, _CommandItem item})>[];

    // 1. Pages
    for (final p in pages) {
      final pageId = p.subtitle;
      final keywords = (kPageSearchKeywords[pageId] ?? const []).join(' ');
      final haystack = '${p.title} $pageId $keywords'.toLowerCase();
      if (!tokens.every(haystack.contains)) continue;
      final s = p.title.toLowerCase() == query
          ? 120
          : (p.title.toLowerCase().startsWith(query) ? 80 : 40);
      scored.add((score: s, item: p));
    }

    // 2. Actions
    for (final a in actions) {
      final haystack = '${a.title} ${a.subtitle}'.toLowerCase();
      if (!tokens.every(haystack.contains)) continue;
      scored.add((score: a.title.toLowerCase().startsWith(query) ? 70 : 35, item: a));
    }

    // 3. Teams
    final teamHits = <({int score, _CommandItem item})>[];
    for (final t in _teams) {
      final numStr = t.teamNumber.toString();
      final nick = t.nickname ?? t.name ?? '';
      final haystack = '$numStr team $numStr $nick'.toLowerCase();
      final numPrefix = tokens.length == 1 &&
          RegExp(r'^\d+$').hasMatch(tokens.first) &&
          numStr.startsWith(tokens.first);
      if (!numPrefix && !tokens.every(haystack.contains)) continue;
      final s = (tokens.length == 1 && numStr == tokens.first)
          ? 160
          : (numPrefix ? 105 : 65);
      final loc = [t.city, t.state].where((e) => e != null && e.isNotEmpty).join(', ');
      teamHits.add((
        score: s,
        item: _CommandItem(
          id: 'team:$numStr',
          group: 'Teams',
          type: 'team',
          title: 'Team $numStr${nick.isNotEmpty ? ' — $nick' : ''}',
          subtitle: loc.isNotEmpty ? loc : 'Open team profile',
          icon: Icons.groups_rounded,
          teamNumber: t.teamNumber,
          action: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => TeamDetailsScreen(
                  team: t,
                  apiService: widget.apiService,
                  eventKey: _eventKey.isNotEmpty ? _eventKey : null,
                ),
              ),
            );
          },
        ),
      ));
    }
    teamHits.sort((a, b) => b.score.compareTo(a.score));
    scored.addAll(teamHits.take(6));

    // 4. Matches
    final matchHits = <({int score, _CommandItem item})>[];
    for (final m in _matches) {
      final label = MatchFormatUtils.formatShortMatch(
        matchKey: m.matchKey,
        matchNumber: m.matchNumber,
        compLevel: m.compLevel,
      );
      final haystack = '$label ${m.matchKey} qm${m.matchNumber} q${m.matchNumber} match ${m.matchNumber}'.toLowerCase();
      if (!tokens.every(haystack.contains)) continue;
      final s = label.toLowerCase() == query ? 130 : 50;
      matchHits.add((
        score: s,
        item: _CommandItem(
          id: 'match:${m.matchKey}',
          group: 'Matches',
          type: 'match',
          title: label,
          subtitle: m.matchKey.isNotEmpty ? m.matchKey : 'Open Matches',
          icon: Icons.sports_score_rounded,
          action: () => widget.onNavigateScreen(9),
        ),
      ));
    }
    matchHits.sort((a, b) => b.score.compareTo(a.score));
    scored.addAll(matchHits.take(5));

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.map((e) => e.item).take(18).toList();
  }

  void _runItem(_CommandItem item) {
    Navigator.of(context).pop();
    item.action();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ObsidianTokens.of(context);
    final items = _buildResults(context);
    if (_selectedIndex >= items.length) {
      _selectedIndex = items.isEmpty ? 0 : items.length - 1;
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 540),
        child: Container(
          decoration: BoxDecoration(
            color: tokens.surface.withValues(alpha: ObsidianTokens.isFrosted ? 0.94 : 1.0),
            borderRadius: BorderRadius.circular(ObsidianTokens.isFrosted ? 18 : 12),
            border: Border.all(color: tokens.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.36),
                blurRadius: 48,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Focus(
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
                return KeyEventResult.ignored;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowDown && items.isNotEmpty) {
                setState(() => _selectedIndex = (_selectedIndex + 1) % items.length);
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowUp && items.isNotEmpty) {
                setState(() => _selectedIndex = _selectedIndex <= 0 ? items.length - 1 : _selectedIndex - 1);
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.enter && items.isNotEmpty) {
                _runItem(items[_selectedIndex]);
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, size: 20, color: tokens.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          focusNode: _focusNode,
                          autofocus: true,
                          onChanged: (_) => setState(() => _selectedIndex = 0),
                          style: TextStyle(fontSize: 15, color: tokens.ink),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            hintText: context.tr(
                              'cmdk.placeholder',
                              'Search pages, teams (e.g. 254), matches (e.g. q12), or actions...',
                            ),
                            hintStyle: TextStyle(color: tokens.muted, fontSize: 14),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: tokens.surface2,
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: tokens.border),
                        ),
                        child: Text('Esc', style: TextStyle(fontSize: 10.5, color: tokens.muted)),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: tokens.border),
                Flexible(
                  child: items.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.search_off_rounded, size: 28, color: tokens.muted.withValues(alpha: 0.7)),
                              const SizedBox(height: 8),
                              Text(
                                'No matching pages, teams, matches, or actions.',
                                style: TextStyle(fontSize: 13, color: tokens.muted),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(6),
                          itemCount: items.length,
                          itemBuilder: (ctx, idx) {
                            final item = items[idx];
                            final showGroup = idx == 0 || items[idx - 1].group != item.group;
                            final selected = idx == _selectedIndex;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (showGroup)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                                    child: Text(
                                      item.group.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.6,
                                        color: tokens.muted,
                                      ),
                                    ),
                                  ),
                                InkWell(
                                  borderRadius: BorderRadius.circular(ObsidianTokens.isFrosted ? 12 : 6),
                                  onTap: () => _runItem(item),
                                  onHover: (hovering) {
                                    if (hovering && _selectedIndex != idx) {
                                      setState(() => _selectedIndex = idx);
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: selected ? tokens.surface2 : Colors.transparent,
                                      borderRadius: BorderRadius.circular(ObsidianTokens.isFrosted ? 12 : 6),
                                      border: selected
                                          ? Border(left: BorderSide(color: tokens.accent, width: 2))
                                          : null,
                                    ),
                                    child: Row(
                                      children: [
                                        if (item.teamNumber != null)
                                          Padding(
                                            padding: const EdgeInsets.only(right: 10),
                                            child: TeamAvatarBadge(
                                              apiService: widget.apiService,
                                              eventKey: _eventKey,
                                              teamNumber: item.teamNumber!,
                                              size: 20,
                                            ),
                                          )
                                        else
                                          Padding(
                                            padding: const EdgeInsets.only(right: 10),
                                            child: Icon(
                                              item.icon,
                                              size: 18,
                                              color: selected ? tokens.accent : tokens.muted,
                                            ),
                                          ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                item.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w500,
                                                  color: tokens.ink,
                                                ),
                                              ),
                                              if (item.subtitle.isNotEmpty)
                                                Text(
                                                  item.subtitle,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(fontSize: 11.5, color: tokens.muted),
                                                ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: tokens.surface3,
                                            borderRadius: BorderRadius.circular(99),
                                          ),
                                          child: Text(
                                            item.type.toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w600,
                                              color: tokens.muted,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: tokens.surface2,
                    border: Border(top: BorderSide(color: tokens.border)),
                  ),
                  child: Row(
                    children: [
                      Text('↑↓ navigate   ↵ open   Ctrl+K / ⌘K toggle',
                          style: TextStyle(fontSize: 11, color: tokens.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
