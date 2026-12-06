import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/ported_page_kit.dart';

/// Schedule import (#65), the app side of the website's Matches page "Import schedule". A PDF, spreadsheet, HTML or
/// JSON file goes to the server (POST /api/matches/import/parse); a photo is read on the phone with ML Kit text
/// recognition (Android / iOS) and sent as text. Every row is then reviewed and edited; Save stays off while there
/// are errors. Admins only, like Add Match Manually.
class ScheduleImportScreen extends StatefulWidget {
  final ApiService apiService;
  final String eventKey;
  const ScheduleImportScreen({super.key, required this.apiService, required this.eventKey});

  @override
  State<ScheduleImportScreen> createState() => _ScheduleImportScreenState();
}

class _ScheduleImportScreenState extends State<ScheduleImportScreen> {
  final _text = TextEditingController();
  bool _busy = false;
  String? _status;
  Map<String, dynamic>? _state;
  List<Map<String, dynamic>> _rows = [];
  String _mode = 'merge';
  Timer? _debounce;
  int _seq = 0;
  int _rev = 0;

  bool get _ocrSupported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _accept(Map<String, dynamic> res) {
    setState(() {
      _rev++;
      _state = res;
      _rows = jsonMaps(res['rows']);
      _status = null;
    });
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.pickFiles();
    if (!mounted || picked.isEmpty) return;
    final f = picked.first;
    setState(() {
      _busy = true;
      _status = context.tr('import.reading_file', 'Reading the file...');
    });
    try {
      final bytes = await f.readAsBytes();
      final res = await widget.apiService.uploadFile('/api/matches/import/parse', bytes: bytes, filename: f.name, query: {'eventKey': widget.eventKey});
      if (!mounted) return;
      if (res.success) {
        _accept(jsonMap(res.data));
      } else {
        setState(() => _status = res.message ?? context.tr('import.read_failed', "Couldn't read that schedule."));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _status = context.tr('import.read_failed', "Couldn't read that schedule."));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final image = await ImagePicker().pickImage(source: source, imageQuality: 95);
    if (image == null || !mounted) return;
    setState(() {
      _busy = true;
      _status = context.tr('import.reading_photo', 'Reading the photo on this device...');
    });
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFilePath(image.path));
      // Rebuild printed rows left-to-right following each row's slope so perspective tilt doesn't mix adjacent rows.
      final lines = <TextLine>[for (final b in result.blocks) ...b.lines];
      lines.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      final rows = <List<TextLine>>[];
      for (final l in lines) {
        final cy = l.boundingBox.center.dy;
        final h = l.boundingBox.height;
        List<TextLine>? bestRow;
        var bestDist = double.infinity;
        for (final row in rows) {
          final last = row.last.boundingBox;
          final dist = (cy - last.center.dy).abs();
          final maxH = last.height > h ? last.height : h;
          if (dist < maxH * 0.75 && dist < bestDist) {
            bestDist = dist;
            bestRow = row;
          }
        }
        if (bestRow != null) {
          bestRow.add(l);
        } else {
          rows.add([l]);
        }
      }
      rows.sort((a, b) => a.first.boundingBox.center.dy.compareTo(b.first.boundingBox.center.dy));
      final lowLines = <int>{};
      final text = [
        for (var i = 0; i < rows.length; i++)
          () {
            final cells = rows[i]..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
            if (cells.any((c) => (c.confidence ?? 1) < 0.7)) lowLines.add(i + 1);
            return cells.map((c) => c.text).join('  ');
          }(),
      ].join('\n');
      _text.text = text;
      final res = await widget.apiService.requestJson('POST', '/api/matches/import/parse-text',
          body: {'eventKey': widget.eventKey, 'text': text, 'format': 'photo'});
      if (!mounted) return;
      if (!res.success) {
        setState(() => _status = res.message);
        return;
      }
      final data = jsonMap(res.data);
      if (lowLines.isNotEmpty) {
        final rows0 = jsonMaps(data['rows']).map((r) => lowLines.contains(jsonInt(r['sourceLine'])) ? {...r, 'lowConfidence': true} : r).toList();
        setState(() {
          _rev++;
          _rows = rows0;
          _state = data;
          _status = null;
        });
        await _check(immediate: true);
      } else {
        _accept(data);
      }
    } catch (e) {
      if (mounted) setState(() => _status = context.tr('import.ocr_failed', "Couldn't read the photo. Paste the schedule text instead."));
    } finally {
      await recognizer.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _readText() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _busy = true;
      _status = context.tr('import.reading_text', 'Reading the text...');
    });
    final res = await widget.apiService.requestJson('POST', '/api/matches/import/parse-text', body: {'eventKey': widget.eventKey, 'text': text});
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.success) {
      _accept(jsonMap(res.data));
    } else {
      setState(() => _status = res.message);
    }
  }

  Future<void> _check({bool immediate = false}) async {
    _debounce?.cancel();
    Future<void> run() async {
      final seq = ++_seq;
      final res = await widget.apiService.requestJson('POST', '/api/matches/import/check', body: {'eventKey': widget.eventKey, 'rows': _rows});
      if (!mounted || seq != _seq || !res.success) return;
      final data = jsonMap(res.data);
      setState(() => _state = {..._state ?? {}, ...data});
    }
    if (immediate) {
      await run();
    } else {
      _debounce = Timer(const Duration(milliseconds: 500), run);
    }
  }

  void _edit(int i, Map<String, dynamic> changes) {
    setState(() => _rows[i] = {..._rows[i], ...changes, 'lowConfidence': false});
    _check();
  }

  List<int> _teams(String v) => v.split(RegExp(r'[\s,]+')).map((s) => int.tryParse(s.replaceAll(RegExp(r'\D'), ''))).whereType<int>().toList();

  Future<void> _save() async {
    final removed = jsonList(_state?['removed']).length;
    if (_mode == 'replace' && removed > 0) {
      final ok = await confirmPortedAction(context,
          title: context.tr('import.replace', 'Replace'),
          message: context.tr('import.confirm_replace', "Replace will remove {n} saved matches that aren't in the file. Continue?").replaceAll('{n}', '$removed'));
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    final res = await widget.apiService.requestJson('POST', '/api/matches/import/commit', body: {'eventKey': widget.eventKey, 'rows': _rows, 'mode': _mode});
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.success) {
      final d = jsonMap(res.data);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.tr('import.saved_short', 'Saved {n} matches.').replaceAll('{n}', '${jsonInt(d['saved']) ?? 0}'))));
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message ?? 'Save failed')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('import.title', 'Import schedule')),
        actions: [
          if (_state != null)
            TextButton(
              onPressed: _busy || _errorCount > 0 || _rows.isEmpty ? null : _save,
              child: Text(context.tr('import.save', 'Save schedule')),
            ),
        ],
      ),
      body: _state == null ? _source(context) : _review(context),
    );
  }

  int get _errorCount => jsonMaps(_state?['issues']).where((i) => i['level'] == 'error').length;

  Widget _source(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          context.tr('import.notice',
              'Use a schedule PDF, a photo of the printed schedule, a spreadsheet (CSV, TSV, XLSX), a saved results page (HTML), a TBA or FIRST JSON export, or paste the text. Nothing is saved until you review it.'),
          style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context)),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(onPressed: _busy ? null : _pickFile, icon: const Icon(Icons.upload_file_rounded), label: Text(context.tr('import.file', 'File or photo'))),
          if (_ocrSupported) ...[
            OutlinedButton.icon(
                onPressed: _busy ? null : () => _pickPhoto(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_rounded),
                label: Text(context.tr('import.take_photo', 'Take a photo'))),
            OutlinedButton.icon(
                onPressed: _busy ? null : () => _pickPhoto(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_rounded),
                label: Text(context.tr('import.choose_photo', 'Choose a photo'))),
          ],
        ]),
        if (!_ocrSupported)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(context.tr('import.no_ocr_here', 'Photos are read on Android, iOS or the website. Here, paste the schedule text instead.'),
                style: TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context))),
          ),
        const SizedBox(height: 16),
        TextField(
          controller: _text,
          maxLines: 10,
          decoration: InputDecoration(
            labelText: context.tr('import.paste', 'Or paste the schedule'),
            hintText: 'Q1  9:00 AM  254 1678 118  971 2056 1114',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(onPressed: _busy ? null : _readText, child: Text(context.tr('import.read', 'Read schedule'))),
        ),
        if (_busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
        if (_status != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_status!)),
      ],
    );
  }

  Widget _review(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final issues = jsonMaps(_state!['issues']);
    final diffs = jsonMaps(_state!['diffs']);
    final general = issues.where((i) => i['row'] == null).toList();
    final errors = _errorCount;
    final warnings = issues.length - errors;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            context
                .tr('import.issue_counts', '{e} errors (must fix), {w} warnings')
                .replaceAll('{e}', '$errors')
                .replaceAll('{w}', '$warnings'),
            style: TextStyle(fontWeight: FontWeight.w700, color: errors > 0 ? ObsidianUITheme.errorRed : null),
          ),
        ),
        for (final g in general)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(jsonStr(g['message']), style: TextStyle(fontSize: 12.5, color: g['level'] == 'error' ? ObsidianUITheme.errorRed : muted)),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Wrap(spacing: 8, children: [
            ChoiceChip(
                label: Text(context.tr('import.merge_short', 'Merge')), selected: _mode == 'merge', onSelected: (_) => setState(() => _mode = 'merge')),
            ChoiceChip(
                label: Text(context.tr('import.replace_short', 'Replace')), selected: _mode == 'replace', onSelected: (_) => setState(() => _mode = 'replace')),
            ActionChip(
              label: Text(context.tr('import.swap', 'Swap red and blue')),
              onPressed: () {
                setState(() {
                  _rev++;
                  _rows = _rows.map((r) => {...r, 'red': r['blue'], 'blue': r['red']}).toList();
                });
                _check();
              },
            ),
            ActionChip(
              label: Text(context.tr('import.add_row', 'Add row')),
              onPressed: () {
                final last = _rows.isEmpty ? null : _rows.last;
                setState(() {
                  _rev++;
                  _rows.add({
                    'compLevel': last?['compLevel'] ?? 'qm',
                    'matchNumber': (jsonInt(last?['matchNumber']) ?? 0) + 1,
                    'red': <int>[],
                    'blue': <int>[],
                  });
                });
                _check();
              },
            ),
          ]),
        ),
        if (jsonList(_state!['removed']).isNotEmpty)
          PortedNotice(context
              .tr('import.removed_short', '{n} saved matches are not in the file; Replace removes them.')
              .replaceAll('{n}', '${jsonList(_state!['removed']).length}')),
        for (var i = 0; i < _rows.length; i++)
          _rowCard(context, i, issues.where((x) => jsonInt(x['row']) == i).toList(), i < diffs.length ? jsonStr(diffs[i]['status']) : 'new'),
      ],
    );
  }

  Widget _rowCard(BuildContext context, int i, List<Map<String, dynamic>> rowIssues, String status) {
    final r = _rows[i];
    final hasError = rowIssues.any((x) => x['level'] == 'error');
    final low = jsonBool(r['lowConfidence']);
    final color = hasError ? ObsidianUITheme.errorRed : (low ? Colors.amber : (rowIssues.isNotEmpty ? Colors.orange : null));
    return Card(
      key: ValueKey('row_${_rev}_$i'),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: color ?? Colors.transparent)),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              DropdownButton<String>(
                value: jsonStr(r['compLevel']) == 'practice' ? 'practice' : 'qm',
                items: [
                  DropdownMenuItem(value: 'qm', child: Text(context.tr('import.qual', 'Qual'))),
                  DropdownMenuItem(value: 'practice', child: Text(context.tr('import.practice', 'Practice'))),
                ],
                onChanged: (v) => _edit(i, {'compLevel': v}),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 60,
                child: TextFormField(
                  initialValue: '${r['matchNumber'] ?? ''}',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: '#', isDense: true),
                  onChanged: (v) => _edit(i, {'matchNumber': int.tryParse(v)}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  [context.tr('import.status.$status', status), if (jsonStr(r['timeText']).isNotEmpty) jsonStr(r['timeText'])].join(' · '),
                  style: TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context)),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                tooltip: context.tr('import.remove_row', 'Remove row'),
                onPressed: () {
                  setState(() {
                    _rev++;
                    _rows.removeAt(i);
                  });
                  _check();
                },
              ),
            ]),
            Row(children: [
              Expanded(
                child: TextFormField(
                  initialValue: jsonList(r['red']).join(' '),
                  decoration: InputDecoration(labelText: context.tr('import.red', 'Red'), isDense: true, labelStyle: const TextStyle(color: Colors.red)),
                  onChanged: (v) => _edit(i, {'red': _teams(v)}),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  initialValue: jsonList(r['blue']).join(' '),
                  decoration: InputDecoration(labelText: context.tr('import.blue', 'Blue'), isDense: true, labelStyle: const TextStyle(color: Colors.blue)),
                  onChanged: (v) => _edit(i, {'blue': _teams(v)}),
                ),
              ),
            ]),
            for (final x in rowIssues)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(jsonStr(x['message']),
                    style: TextStyle(fontSize: 12, color: x['level'] == 'error' ? ObsidianUITheme.errorRed : Colors.orange.shade700)),
              ),
            if (jsonStr(r['source']).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(jsonStr(r['source']),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: ObsidianUITheme.getSecondaryTextColor(context))),
              ),
          ],
        ),
      ),
    );
  }
}
