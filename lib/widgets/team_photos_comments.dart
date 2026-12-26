import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'obsidian_image_preview_card.dart';
import 'ported_page_kit.dart';
import 'undoable_delete.dart';

/// Robot photo history (#69): every pit / prescout photo of a team the user can see, grouped by event, newest first.
/// Same data as the website's Team page Photos tab (GET /api/teams/{n}/photos). Tap a photo to enlarge it,
/// or turn on Compare and pick two to see them side by side.
class TeamPhotoHistorySection extends StatefulWidget {
  final ApiService apiService;
  final int teamNumber;
  const TeamPhotoHistorySection({super.key, required this.apiService, required this.teamNumber});

  @override
  State<TeamPhotoHistorySection> createState() => _TeamPhotoHistorySectionState();
}

class _TeamPhotoHistorySectionState extends State<TeamPhotoHistorySection> with AutomaticKeepAliveClientMixin {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _photos = [];
  bool _comparing = false;
  final List<int> _picked = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await widget.apiService.requestJson('GET', '/api/teams/${widget.teamNumber}/photos',
        cacheKey: 'cache_team_photos_${widget.teamNumber}');
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = res.success ? null : (res.message ?? context.tr('photos.load_failed', 'Could not load photos'));
      _photos = res.success ? jsonMaps(res.data) : [];
      _picked.clear();
    });
  }

  String _caption(Map<String, dynamic> p) {
    final parts = <String>[jsonStr(p['fieldLabel']), fmtDateTime(context, p['takenAt'])];
    if (jsonBool(p['isPrescout'])) parts.add(context.tr('photos.prescout', 'Prescout'));
    if (jsonBool(p['fromPartner'])) {
      parts.add(context.tr('photos.partner', 'Alliance partner'));
    } else if (p['scout'] != null) {
      parts.add(jsonStr(p['scout']));
    }
    return parts.where((s) => s.isNotEmpty).join(' · ');
  }

  void _tap(int index) {
    if (!_comparing) {
      ObsidianImagePreviewCard.showZoomDialog(context, jsonStr(_photos[index]['src']), title: _caption(_photos[index]));
      return;
    }
    setState(() {
      if (_picked.contains(index)) {
        _picked.remove(index);
      } else {
        if (_picked.length >= 2) _picked.removeAt(0);
        _picked.add(index);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    if (_loading) return const PortedLoading();
    if (_error != null) return PortedError(message: _error!, onRetry: _load);
    final groups = <String, List<int>>{};
    for (var i = 0; i < _photos.length; i++) {
      groups.putIfAbsent(jsonStr(_photos[i]['eventKey']), () => []).add(i);
    }
    final pair = _picked.map((i) => _photos[i]).toList()
      ..sort((a, b) => jsonStr(a['takenAt']).compareTo(jsonStr(b['takenAt'])));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          PortedSection(
            title: context.tr('photos.title', 'Robot Photo History'),
            icon: Icons.photo_library_rounded,
            subtitle: context.tr('photos.notice', "Every photo of this robot from pit scouting and prescouting, newest first, including alliance partners' photos."),
            actions: [
              if (_photos.length >= 2)
                FilterChip(
                  selected: _comparing,
                  label: Text(context.tr('photos.compare', 'Compare')),
                  avatar: const Icon(Icons.compare_rounded, size: 16),
                  onSelected: (v) => setState(() {
                    _comparing = v;
                    _picked.clear();
                  }),
                ),
            ],
            child: _photos.isEmpty
                ? Text(context.tr('photos.none', 'No photos of this robot yet. Photos added on Pit Scout or Prescout show up here.'),
                    style: TextStyle(color: muted))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_comparing && pair.length < 2)
                        Text(context.tr('photos.compare_hint', 'Pick two photos to see them side by side.'), style: TextStyle(color: muted)),
                      if (_comparing && pair.length == 2)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final p in pair)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Column(
                                    children: [
                                      AspectRatio(
                                        aspectRatio: 3 / 4,
                                        child: photoWidget(jsonStr(p['src']), fit: BoxFit.contain) ?? const SizedBox.shrink(),
                                      ),
                                      Text(jsonStr(p['eventName'], jsonStr(p['eventKey'])),
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                      Text(_caption(p), style: TextStyle(fontSize: 11, color: muted), textAlign: TextAlign.center),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      for (final entry in groups.entries) ...[
                        const SizedBox(height: 12),
                        Text(
                          jsonStr(_photos[entry.value.first]['eventName'],
                              entry.key.isEmpty ? context.tr('photos.no_event', 'No event') : entry.key),
                          style: TextStyle(fontWeight: FontWeight.w600, color: ObsidianUITheme.getPrimaryTextColor(context)),
                        ),
                        const SizedBox(height: 6),
                        GridView.count(
                          crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 5 : 3,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisSpacing: 6,
                          mainAxisSpacing: 6,
                          children: [
                            for (final i in entry.value)
                              GestureDetector(
                                onTap: () => _tap(i),
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: _picked.contains(i) ? ObsidianUITheme.primaryAccent : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: Tooltip(
                                      message: _caption(_photos[i]),
                                      child: photoWidget(jsonStr(_photos[i]['src']), fit: BoxFit.cover) ?? const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Pick-list comments (#52) for one team: Pro / Con / Note, with add, and edit / delete on your own (admins: any).
/// Same data as the website (/api/pick-list/comments); only your team sees them.
class PickCommentsSection extends StatefulWidget {
  final ApiService apiService;
  final int teamNumber;
  final String? eventKey;
  final VoidCallback? onChanged;
  final bool showHeader;
  const PickCommentsSection({
    super.key,
    required this.apiService,
    required this.teamNumber,
    required this.eventKey,
    this.onChanged,
    this.showHeader = true,
  });

  /// Opens the thread in a bottom sheet (used by the Pick List screen).
  static Future<void> showSheet(BuildContext context, ApiService api, int teamNumber, String? eventKey, {VoidCallback? onChanged}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: ObsidianUITheme.getSurfaceColor(context),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => SingleChildScrollView(
          controller: scroll,
          padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.viewInsetsOf(ctx).bottom + 16),
          child: PickCommentsSection(apiService: api, teamNumber: teamNumber, eventKey: eventKey, onChanged: onChanged),
        ),
      ),
    );
  }

  @override
  State<PickCommentsSection> createState() => _PickCommentsSectionState();
}

class _PickCommentsSectionState extends State<PickCommentsSection> {
  bool _loading = true;
  bool _submitting = false;
  bool _allEvents = false;
  List<Map<String, dynamic>> _comments = [];
  String _kind = 'note';
  final TextEditingController _body = TextEditingController();

  bool get _canWrite => (widget.apiService.currentUser?.role ?? 'SCOUT').toUpperCase() != 'SCOUT';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final ev = widget.eventKey ?? '';
    if (ev.isEmpty && !_allEvents) {
      setState(() {
        _loading = false;
        _comments = [];
      });
      return;
    }
    setState(() => _loading = true);
    final res = await widget.apiService.requestJson('GET', '/api/pick-list/comments', query: {
      if (ev.isNotEmpty) 'eventKey': ev,
      'teamNumber': '${widget.teamNumber}',
      if (_allEvents) 'allEvents': 'true',
    });
    if (!mounted) return;
    setState(() {
      _loading = false;
      _comments = res.success ? [for (final c in jsonMaps(res.data)) if (!UndoableDelete.isPending('comment:${c['id']}')) c] : [];
    });
  }

  Future<void> _add() async {
    final text = _body.text.trim();
    if (_submitting || text.isEmpty || (widget.eventKey ?? '').isEmpty) return;
    setState(() => _submitting = true);
    try {
      final res = await widget.apiService.requestJson('POST', '/api/pick-list/comments',
          body: {'eventKey': widget.eventKey, 'teamNumber': widget.teamNumber, 'kind': _kind, 'body': text});
      if (!mounted) return;
      if (reportResult(context, res, action: context.tr('comments.add', 'Add comment'))) {
        _body.clear();
        widget.onChanged?.call();
        _load();
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _edit(Map<String, dynamic> c) async {
    final text = await promptPortedText(context,
        title: context.tr('comments.edit', 'Edit'), label: context.tr('comments.title', 'Comment'), initial: jsonStr(c['body']));
    if (text == null || text.trim().isEmpty || !mounted) return;
    final res = await widget.apiService.requestJson('PUT', '/api/pick-list/comments/${c['id']}', body: {'kind': c['kind'], 'body': text});
    if (!mounted) return;
    if (reportResult(context, res, action: context.tr('comments.edit', 'Edit'))) {
      widget.onChanged?.call();
      _load();
    }
  }

  void _delete(Map<String, dynamic> c) {
    final api = widget.apiService;
    final key = 'comment:${c['id']}';
    UndoableDelete.start(
      context,
      key: key,
      message: context.tr('comments.deleted', 'Comment deleted'),
      commit: () async {
        final res = await api.requestJson('DELETE', '/api/pick-list/comments/${c['id']}');
        return res.success ? null : (res.message ?? 'Request failed');
      },
      onChanged: () {
        if (!mounted) return;
        if (UndoableDelete.isPending(key)) {
          setState(() => _comments = [for (final other in _comments) if (other['id'] != c['id']) other]);
          return;
        }
        widget.onChanged?.call();
        _load();
      },
    );
  }

  String _kindLabel(String k) => {
        'pro': context.tr('comments.pro', 'Pro'),
        'con': context.tr('comments.con', 'Con'),
        'note': context.tr('comments.note', 'Note'),
      }[k] ??
      k;

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final kindColor = {'pro': Colors.green, 'con': Colors.red, 'note': muted};
    final kindIcon = {'pro': Icons.thumb_up_rounded, 'con': Icons.thumb_down_rounded, 'note': Icons.sticky_note_2_rounded};
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          value: _allEvents,
          title: Text(context.tr('comments.all_events', 'Show comments from earlier events'), style: const TextStyle(fontSize: 13)),
          onChanged: (v) {
            _allEvents = v;
            _load();
          },
        ),
        if (_loading)
          const PortedLoading()
        else if (_comments.isEmpty)
          Text(context.tr('comments.none', 'No comments yet.'), style: TextStyle(color: muted))
        else
          for (final c in _comments)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(kindIcon[c['kind']] ?? Icons.notes, color: kindColor[c['kind']], size: 20),
              title: Text(jsonStr(c['body'])),
              subtitle: Text(
                '${_kindLabel(jsonStr(c['kind']))} · ${jsonStr(c['authorName'])} · ${fmtDateTime(context, c['createdAt'])}'
                '${_allEvents ? ' · ${jsonStr(c['eventKey'])}' : ''}',
                style: TextStyle(fontSize: 11.5, color: muted),
              ),
              trailing: _canWrite && jsonBool(c['canEdit'])
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(icon: const Icon(Icons.edit_rounded, size: 18), tooltip: context.tr('comments.edit', 'Edit'), onPressed: () => _edit(c)),
                      IconButton(icon: const Icon(Icons.delete_rounded, size: 18), tooltip: context.tr('comments.delete', 'Delete'), onPressed: () => _delete(c)),
                    ])
                  : null,
            ),
        if (_canWrite && (widget.eventKey ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final k in const ['pro', 'con', 'note'])
                ChoiceChip(
                  label: Text(_kindLabel(k)),
                  selected: _kind == k,
                  onSelected: (_) => setState(() => _kind = k),
                ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _body,
            maxLength: 500,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(hintText: context.tr('comments.placeholder', 'Add a comment (500 characters max)'), isDense: true),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _submitting ? null : _add,
              icon: const Icon(Icons.add_comment_rounded, size: 18),
              label: Text(context.tr('comments.add', 'Add comment')),
            ),
          ),
        ],
      ],
    );
    if (!widget.showHeader) return list;
    return PortedSection(
      title: context.tr('comments.heading', 'Pick-List Comments'),
      icon: Icons.forum_rounded,
      subtitle: context.tr('comments.notice', 'Pros, cons and notes your team wrote about this robot. Only your team sees them.'),
      child: list,
    );
  }
}
