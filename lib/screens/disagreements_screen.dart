import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/ported_page_kit.dart';

/// Scout disagreements (#28): robot-matches where two scouts entered different values, with keep A / keep B /
/// average / both fine. Same data as the website's Data Validation "Scout Disagreements" tab.
class DisagreementsScreen extends StatefulWidget {
  final ApiService apiService;
  final String eventKey;
  const DisagreementsScreen({super.key, required this.apiService, required this.eventKey});

  @override
  State<DisagreementsScreen> createState() => _DisagreementsScreenState();
}

class _DisagreementsScreenState extends State<DisagreementsScreen> {
  bool _loading = true;
  bool _showResolved = false;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await widget.apiService.requestJson('GET', '/api/data-validation/disagreements', query: {'eventKey': widget.eventKey});
    if (!mounted) return;
    setState(() {
      _loading = false;
      _data = res.success ? jsonMap(res.data) : null;
      _error = res.success ? null : (res.message ?? 'Request failed');
    });
  }

  Future<void> _resolve(Map<String, dynamic> d, String choice, [String? entryId]) async {
    final res = await widget.apiService.requestJson('POST', '/api/data-validation/resolutions', body: {
      'eventKey': d['eventKey'],
      'matchKey': d['matchKey'],
      'targetTeamNumber': d['targetTeamNumber'],
      'choice': choice,
      'chosenEntryId': entryId,
    });
    if (!mounted) return;
    if (!res.success) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message ?? 'Could not save')));
      return;
    }
    await _load();
  }

  String _show(dynamic v) => v == null ? '–' : '$v';

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final items = jsonMaps(_data?['items']).where((d) => _showResolved || d['choice'] == null).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('dv.disagreements_title', 'Scout Disagreements'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            PortedNotice(context.tr('dv.disagreements_notice',
                'Robot-matches where two scouts entered different values. Pick which entry is right, average them, or mark both fine. Decisions are used by analytics when double-scout merging is on.')),
            if (_data != null && !jsonBool(_data!['mergeOn']))
              PortedNotice(context.tr('dv.merge_off',
                  'Double-scout merging is off for your team, so analytics still count each entry. Decisions are saved and used once it is turned on.')),
            SwitchListTile(
              title: Text(context.tr('dv.show_resolved', 'Show reviewed')),
              value: _showResolved,
              onChanged: (v) => setState(() => _showResolved = v),
            ),
            if (_loading)
              const PortedLoading()
            else if (_error != null)
              PortedError(message: _error!, onRetry: _load)
            else if (items.isEmpty)
              PortedNotice(jsonMaps(_data?['items']).isEmpty
                  ? context.tr('dv.none', 'No disagreements at this event.')
                  : context.tr('dv.all_reviewed', 'Everything has been reviewed.'))
            else
              for (final d in items)
                Builder(builder: (context) {
                  final entries = jsonMaps(d['entries']);
                  String letter(int i) => String.fromCharCode(65 + i);
                  return PortedSection(
                    title: '${jsonStr(d['matchKey'])} · ${context.tr('dv.team', 'Team {n}').replaceAll('{n}', '${d['targetTeamNumber']}')}',
                    subtitle: [
                      for (var i = 0; i < entries.length; i++) '${letter(i)}: ${jsonStr(entries[i]['username']).isEmpty ? 'Scout' : jsonStr(entries[i]['username'])}',
                      if (d['choice'] != null) '(${jsonStr(d['choice'])})',
                    ].join('  '),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final f in jsonMaps(d['diffs']))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '${jsonStr(f['key'])}: ${[for (var i = 0; i < jsonList(f['values']).length; i++) '${letter(i)} ${_show(jsonList(f['values'])[i])}'].join('  |  ')}',
                              style: TextStyle(fontSize: 12.5, color: muted),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (var i = 0; i < entries.length; i++)
                            OutlinedButton(
                              onPressed: () => _resolve(d, 'keep', jsonStr(entries[i]['id'])),
                              child: Text(context.tr('dv.keep', 'Keep {who}').replaceAll('{who}', letter(i))),
                            ),
                          OutlinedButton(onPressed: () => _resolve(d, 'average'), child: Text(context.tr('dv.use_average', 'Use the average'))),
                          OutlinedButton(onPressed: () => _resolve(d, 'both_fine'), child: Text(context.tr('dv.both_fine', 'Both fine'))),
                          if (d['choice'] != null)
                            TextButton(onPressed: () => _resolve(d, 'clear'), child: Text(context.tr('dv.undo', 'Undo decision'))),
                        ]),
                      ],
                    ),
                  );
                }),
          ],
        ),
      ),
    );
  }
}
