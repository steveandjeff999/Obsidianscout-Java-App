import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';

/// Reported chat messages for an admin to close, edit or delete.
class ChatReportsDialog extends StatefulWidget {
  final ApiService apiService;

  const ChatReportsDialog({super.key, required this.apiService});

  @override
  State<ChatReportsDialog> createState() => _ChatReportsDialogState();
}

class _ChatReportsDialogState extends State<ChatReportsDialog> {
  static const _reasons = {
    'harassment': 'Bullying or harassment',
    'inappropriate': 'Inappropriate content',
    'safety': 'Someone may be unsafe',
    'spam': 'Spam',
    'other': 'Something else',
  };

  final _text = TextEditingController();
  List<Map<String, dynamic>>? _reports;
  String? _error;
  String? _editingId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await widget.apiService.fetchChatReports();
    if (!mounted) return;
    setState(() {
      _saving = false;
      _editingId = null;
      if (result.isSuccess) _reports = result.data;
      _error = result.isSuccess ? null : result.message;
    });
  }

  Future<void> _resolve(String id, {bool deleteMessage = false, bool hideMessage = false, String? newContent}) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.apiService.resolveChatReport(id, deleteMessage: deleteMessage, hideMessage: hideMessage, newContent: newContent);
    if (!mounted) return;
    if (result.isSuccess) return _load();
    setState(() {
      _saving = false;
      _error = result.message;
    });
  }

  String _time(Object? value) {
    final time = DateTime.tryParse('$value')?.toLocal();
    if (time == null) return '';
    final format = MaterialLocalizations.of(context);
    return '${format.formatShortDate(time)} ${format.formatTimeOfDay(TimeOfDay.fromDateTime(time))}';
  }

  @override
  Widget build(BuildContext context) {
    final textColor = ObsidianUITheme.getPrimaryTextColor(context);
    final reports = _reports;
    return AlertDialog(
      backgroundColor: ObsidianUITheme.getSurfaceColor(context),
      scrollable: true,
      title: Text(context.tr('chat.reports', 'Reported messages'), style: TextStyle(color: textColor)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!, style: const TextStyle(color: ObsidianUITheme.errorRed)),
            ),
          if (reports == null && _error == null) const Center(child: CircularProgressIndicator()),
          if (reports != null && reports.isEmpty)
            Text(context.tr('chat.reports_empty', 'No reports to review.'), style: TextStyle(color: textColor)),
          for (final report in reports ?? const <Map<String, dynamic>>[]) _card(report, textColor),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('chat.reports_close', 'Close'))),
      ],
    );
  }

  Widget _card(Map<String, dynamic> report, Color textColor) {
    final id = '${report['id']}';
    final original = '${report['messageContent']}';
    final exists = report['messageExists'] == true;
    final current = report['currentContent'] as String? ?? original;
    final details = '${report['details'] ?? ''}';
    final small = TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context), fontSize: 13);
    final reason = context.tr('chat.report_reason_${report['reason']}', _reasons[report['reason']] ?? '${report['reason']}');
    return Padding(
      key: ValueKey(id),
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${report['reportedUsername']} · $reason', style: TextStyle(color: textColor, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          SelectableText(original, style: TextStyle(color: textColor)),
          const SizedBox(height: 6),
          Text('${report['program']} ${report['teamNumber']} · #${report['groupName']} · ${_time(report['messageSentAt'])}', style: small),
          Text('${context.tr('chat.reports_by', 'Reported by')} ${report['reporterUsername']} · ${_time(report['createdAt'])}', style: small),
          if (details.isNotEmpty) Text(details, style: small),
          if (report['messageHidden'] == true) Text(context.tr('chat.reports_hidden', 'This message is already hidden from non-admins.'), style: small),
          if (!exists) Text(context.tr('chat.reports_gone', 'This message was already deleted.'), style: small),
          if (exists && current != original) ...[
            Text(context.tr('chat.reports_now', 'Edited since the report. It now says:'), style: small),
            SelectableText(current, style: TextStyle(color: textColor)),
          ],
          if (_editingId == id) ...[
            TextField(
              controller: _text,
              minLines: 1,
              maxLines: 5,
              style: TextStyle(color: textColor),
              decoration: InputDecoration(labelText: context.tr('chat.edit_message', 'Edit Message')),
            ),
            const SizedBox(height: 8),
          ],
          Wrap(
            alignment: WrapAlignment.end,
            children: _editingId == id
                ? [
                    TextButton(
                      onPressed: _saving ? null : () => setState(() => _editingId = null),
                      child: Text(context.tr('chat.cancel', 'Cancel')),
                    ),
                    FilledButton(
                      onPressed: _saving
                          ? null
                          : () {
                              final text = _text.text.trim();
                              if (text.isNotEmpty) _resolve(id, newContent: text);
                            },
                      child: Text(context.tr('chat.reports_save', 'Save and close report')),
                    ),
                  ]
                : [
                    TextButton(
                      onPressed: _saving ? null : () => _resolve(id),
                      child: Text(context.tr('chat.reports_dismiss', 'Close report')),
                    ),
                    if (exists) ...[
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                  _text.text = current;
                                  _editingId = id;
                                }),
                        child: Text(context.tr('chat.edit_message', 'Edit Message')),
                      ),
                      if (report['messageHidden'] != true)
                        TextButton(
                          onPressed: _saving ? null : () => _resolve(id, hideMessage: true),
                          child: Text(context.tr('chat.hide', 'Hide from non-admins')),
                        ),
                      TextButton(
                        style: TextButton.styleFrom(foregroundColor: ObsidianUITheme.errorRed),
                        onPressed: _saving ? null : () => _resolve(id, deleteMessage: true),
                        child: Text(context.tr('chat.reports_delete', 'Delete message')),
                      ),
                    ],
                  ],
          ),
        ],
      ),
    );
  }
}
