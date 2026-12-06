import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'ported_page_kit.dart';

/// Defense target suggestions (#42) for one match: a shield button that opens a sheet with the same data as the
/// website's Match Planning Defense card (GET /api/matches/defense-plan).
class DefensePlanButton extends StatelessWidget {
  final ApiService apiService;
  final String? matchKey;
  const DefensePlanButton({super.key, required this.apiService, required this.matchKey});

  @override
  Widget build(BuildContext context) {
    if (!apiService.hasFeature('defense_plan')) return const SizedBox.shrink();
    return IconButton(
      tooltip: context.tr('defense.title', 'Defense'),
      icon: const Icon(Icons.shield_outlined),
      onPressed: matchKey == null || matchKey!.isEmpty
          ? null
          : () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => _DefenseSheet(apiService: apiService, matchKey: matchKey!),
              ),
    );
  }
}

class _DefenseSheet extends StatefulWidget {
  final ApiService apiService;
  final String matchKey;
  const _DefenseSheet({required this.apiService, required this.matchKey});

  @override
  State<_DefenseSheet> createState() => _DefenseSheetState();
}

class _DefenseSheetState extends State<_DefenseSheet> {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await widget.apiService.requestJson('GET', '/api/matches/defense-plan', query: {'matchKey': widget.matchKey});
    if (!mounted) return;
    setState(() {
      _data = res.success ? jsonMap(res.data) : null;
      _error = res.success ? null : (res.message ?? 'Request failed');
    });
  }

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final d = _data;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: d == null
            ? (_error != null ? PortedError(message: _error!, onRetry: _load) : const PortedLoading())
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('defense.title', 'Defense'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(jsonStr(d['recommendation']), style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (jsonStr(d['note']).isNotEmpty) Text(jsonStr(d['note']), style: TextStyle(fontSize: 12, color: muted)),
                  const SizedBox(height: 8),
                  for (final o in jsonMaps(d['options']).take(6))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${o['defender']} → ${o['opponent']}'),
                      subtitle: Text(
                        '${context.tr('defense.col_saved', 'Points saved')} ${(jsonDouble(o['pointsSaved']) ?? 0).round()}'
                        ' · ${context.tr('defense.col_cost', 'Offense given up')} ${(jsonDouble(o['defenderOffense']) ?? 0).round()}'
                        ' · ${jsonStr(o['confidence'])}',
                      ),
                      trailing: Text(
                        '${(jsonDouble(o['net']) ?? 0) >= 0 ? '+' : ''}${(jsonDouble(o['net']) ?? 0).round()}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: (jsonDouble(o['net']) ?? 0) > 0 ? ObsidianUITheme.successGreen : null,
                        ),
                      ),
                    ),
                  Text(jsonStr(d['source']), style: TextStyle(fontSize: 11, color: muted)),
                ],
              ),
      ),
    );
  }
}
