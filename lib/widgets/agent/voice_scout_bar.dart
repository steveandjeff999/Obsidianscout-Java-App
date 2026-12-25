import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/voice_scout.dart';
import '../../theme/obsidian_ui_theme.dart';
import '../obsidian_feedback.dart';
import '../obsidian_glass_card.dart';
import '../ported_page_kit.dart';

/// The microphone button above the match form, and the questions voice scouting saved for after the match.
class VoiceScoutBar extends StatefulWidget {
  final VoiceScout voice;
  const VoiceScoutBar({super.key, required this.voice});

  @override
  State<VoiceScoutBar> createState() => _VoiceScoutBarState();
}

class _VoiceScoutBarState extends State<VoiceScoutBar> {
  final Map<String, TextEditingController> _answers = {};

  @override
  void dispose() {
    for (final c in _answers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _resolve(VoiceQuestion q) {
    final text = _answers[q.id]?.text.trim() ?? '';
    if (text.isEmpty) return;
    final problem = widget.voice.answer(q, text);
    if (problem != null) {
      ObsidianFeedback.showWarning(context, message: '${context.tr('ai.voice.bad_answer', 'That answer does not fit the field: ')}$problem');
    }
  }

  String _error(BuildContext context, String reason) => switch (reason) {
        'permission' => context.tr('agent.app.voice.permission', 'Allow the microphone for ObsidianScout in your device settings to use voice scouting.'),
        'failed' => context.tr('ai.voice.failed', 'Voice connection failed'),
        _ => reason,
      };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.voice,
        builder: (context, _) {
          final v = widget.voice;
          final listening = v.state == VoiceScoutState.listening;
          final connecting = v.state == VoiceScoutState.connecting;
          final questions = v.openQuestions;
          return ObsidianGlassCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                FilledButton.tonalIcon(
                  onPressed: v.state == VoiceScoutState.idle ? v.start : v.stop,
                  icon: Icon(listening || connecting ? Icons.stop_rounded : Icons.mic_none_rounded, size: 18),
                  label: Text(listening || connecting ? context.tr('ai.voice.stop', 'Stop voice') : context.tr('ai.voice.start', 'Voice scout')),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      connecting
                          ? context.tr('ai.voice.connecting', 'Connecting…')
                          : listening
                              ? context.tr('ai.voice.listening', 'Listening…')
                              : v.error == null
                                  ? ''
                                  : _error(context, v.error!),
                      style: TextStyle(fontSize: 13, color: v.error != null && !listening && !connecting ? ObsidianUITheme.errorRed : ObsidianUITheme.getSecondaryTextColor(context)),
                    ),
                  ),
                ),
              ]),
              if (questions.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(context.tr('ai.voice.questions', 'Questions to answer'), style: const TextStyle(fontWeight: FontWeight.w600)),
                for (final q in questions)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(q.question, style: const TextStyle(fontSize: 13.5)),
                      // A TextField, not a form field, so answering never sets off the scouting form's validation.
                      TextField(
                        controller: _answers.putIfAbsent(q.id, TextEditingController.new),
                        decoration: InputDecoration(
                            hintText: q.fieldId == null
                                ? context.tr('ai.voice.answer_note', 'Answer')
                                : context.tr('ai.voice.answer_field', 'Answer (fills the related field)')),
                        onSubmitted: (_) => _resolve(q),
                      ),
                      Row(children: [
                        TextButton(onPressed: () => _resolve(q), child: Text(context.tr('ai.voice.resolve', 'Resolve'))),
                        TextButton(onPressed: () => v.dismissQuestion(q), child: Text(context.tr('ai.voice.dismiss', 'Dismiss'))),
                      ]),
                    ]),
                  ),
              ],
            ]),
          );
        },
      );
}

/// What voice scouting heard and did, shown with a saved entry.
class VoiceLogTile extends StatelessWidget {
  final List<Map<String, dynamic>> rows;
  const VoiceLogTile({super.key, required this.rows});

  @override
  Widget build(BuildContext context) {
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final kinds = {
      'heard': context.tr('agent.app.voice.heard', 'Heard'),
      'action': context.tr('agent.app.voice.did', 'Did'),
      'question': context.tr('agent.app.voice.asked', 'Asked'),
      'session': context.tr('agent.app.voice.session', 'Session'),
    };
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(context.trArgs('agent.app.voice.log', 'Voice log ({n})', {'n': '${rows.length}'}), style: const TextStyle(fontSize: 14)),
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 72, child: Text(kinds[r['kind']] ?? jsonStr(r['kind']), style: TextStyle(fontSize: 12, color: muted))),
              Expanded(child: Text(jsonStr(r['text']), style: const TextStyle(fontSize: 13))),
            ]),
          ),
      ],
    );
  }
}
