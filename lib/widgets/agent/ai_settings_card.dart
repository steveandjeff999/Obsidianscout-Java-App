import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/agent_models.dart';
import '../../services/agent_service.dart';
import '../../services/api_service.dart';
import '../../services/voice_scout_prefs.dart';
import '../../theme/obsidian_ui_theme.dart';
import '../obsidian_feedback.dart';
import '../ported_page_kit.dart';

/// Settings > AI Features: the account's assistant switch, voice scouting on this device, and the user's own
/// External API key. The key goes to the server, which stores it encrypted; the app keeps no copy.
class AiSettingsCard extends StatefulWidget {
  final ApiService apiService;
  const AiSettingsCard({super.key, required this.apiService});

  @override
  State<AiSettingsCard> createState() => _AiSettingsCardState();
}

class _AiSettingsCardState extends State<AiSettingsCard> {
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    VoiceScoutPrefs.load();
  }

  Future<void> _toggle(bool value) async {
    setState(() => _saving = true);
    final res = await widget.apiService.setLocalAiEnabled(value);
    if (!mounted) return;
    setState(() => _saving = false);
    reportResult(context, res,
        action: context.tr('ai.settings.label', 'AI Assistant'),
        success: value
            ? context.tr('agent.app.assistant_on', 'AI Assistant turned on')
            : context.tr('agent.app.assistant_off', 'AI Assistant turned off'));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.apiService.permissionsNotifier, VoiceScoutPrefs.enabled]),
      builder: (context, _) {
        final on = widget.apiService.localAiEnabled;
        final voice = VoiceScoutPrefs.enabled.value;
        return PortedSection(
          title: context.tr('ai.settings.section_title', 'AI Features'),
          icon: Icons.auto_awesome_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('ai.settings.label', 'AI Assistant')),
                subtitle: Text(context.tr('agent.app.assistant_desc',
                    'Turns on the Assistant page for your account, here and on the website. It answers with your own API key, or with a model that runs on this device.')),
                value: on,
                onChanged: _saving ? null : _toggle,
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(context.tr('ai.voice.label', 'Voice Scouting')),
                subtitle: Text(context.tr('agent.app.voice_desc',
                    'Adds a microphone button to match scouting on this device. While it is on, audio is streamed to Google Gemini using your own API key. Off by default.')),
                value: voice,
                onChanged: VoiceScoutPrefs.set,
              ),
              if (on || voice) ...[
                const Divider(height: 24),
                Text(context.tr('ai.external.title', 'External AI API Key'),
                    style: TextStyle(fontWeight: FontWeight.w600, color: ObsidianUITheme.getPrimaryTextColor(context))),
                const SizedBox(height: 8),
                AiConfigForm(service: AgentService(widget.apiService)),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Settings > Team AI (admins): the key background automations use, and the daily digest.
class TeamAiSettingsCard extends StatelessWidget {
  final ApiService apiService;
  const TeamAiSettingsCard({super.key, required this.apiService});

  @override
  Widget build(BuildContext context) => PortedSection(
        title: context.tr('agent.app.team_title', 'Team AI Settings'),
        icon: Icons.groups_outlined,
        subtitle: context.tr('agent.app.team_desc', 'Used by background automations when the person who made them has no API key of their own.'),
        child: AiConfigForm(service: AgentService(apiService), team: true),
      );
}

/// Provider, model, address and key. [team] edits the team's key instead of the user's own.
class AiConfigForm extends StatefulWidget {
  final AgentService service;
  final bool team;
  const AiConfigForm({super.key, required this.service, this.team = false});

  @override
  State<AiConfigForm> createState() => _AiConfigFormState();
}

class _AiConfigFormState extends State<AiConfigForm> {
  final _model = TextEditingController();
  final _baseUrl = TextEditingController();
  final _key = TextEditingController();
  AiExternalConfig? _config;
  String _provider = AiProvider.all.first.id;
  bool _digest = false;
  bool _adult = false;
  bool _busy = false;
  String? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _model.dispose();
    _baseUrl.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final res = widget.team ? await widget.service.teamSettings() : await widget.service.externalConfig();
    if (!mounted) return;
    setState(() {
      _error = res.success ? null : (res.message ?? context.tr('agent.app.load_failed', 'Could not load this. Check your connection.'));
      if (res.success) _show(res.data!);
    });
  }

  void _show(AiExternalConfig c) {
    _config = c;
    _provider = AiProvider.all.any((p) => p.id == c.provider) ? c.provider : AiProvider.all.first.id;
    final p = AiProvider.byId(_provider);
    _model.text = c.model.isNotEmpty ? c.model : p.defaultModel;
    _baseUrl.text = c.baseUrl.isNotEmpty ? c.baseUrl : p.baseUrl;
    _digest = c.automationDigestEnabled;
    _adult = c.adultConfirmed;
    _key.clear();
  }

  void _pickProvider(String? id) {
    if (id == null || id == _provider) return;
    final p = AiProvider.byId(id);
    setState(() {
      _provider = id;
      _model.text = p.defaultModel;
      _baseUrl.text = p.baseUrl;
    });
  }

  Map<String, dynamic> _body() => {
        'provider': _provider,
        'model': _model.text.trim(),
        'baseUrl': _baseUrl.text.trim(),
        if (_key.text.trim().isNotEmpty) 'apiKey': _key.text.trim(),
        if (widget.team) 'automationDigestEnabled': _digest,
      };

  Future<void> _save({bool clearKey = false}) async {
    setState(() => _busy = true);
    final body = _body();
    if (clearKey) {
      body.remove('apiKey');
      body['clearApiKey'] = true;
    }
    final res = widget.team ? await widget.service.saveTeamSettings(body) : await widget.service.saveExternalConfig(body);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = null;
      if (res.success) _show(res.data!);
    });
    reportResult(context, res,
        action: context.tr('common.save', 'Save'), success: context.tr('ai.external.saved', 'External AI API configuration saved'));
  }

  Future<void> _remove() async {
    final ok = await confirmPortedAction(context,
        title: context.tr('ai.external.remove', 'Remove'),
        message: widget.team
            ? context.tr('agent.app.team_confirm_clear', 'Remove the team\'s saved API key? Automations made by people without their own key stop working.')
            : context.tr('ai.external.confirm_remove', 'Remove your saved External AI API key?'),
        confirmLabel: context.tr('ai.external.remove', 'Remove'),
        destructive: true);
    if (!ok || !mounted) return;
    if (widget.team) return _save(clearKey: true);
    setState(() => _busy = true);
    final res = await widget.service.deleteExternalConfig();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res.success) _show(AiExternalConfig(adultConfirmed: _adult));
    });
    reportResult(context, res,
        action: context.tr('ai.external.remove', 'Remove'), success: context.tr('ai.external.removed', 'External AI API key removed'));
  }

  Future<void> _setAdult(bool value) async {
    setState(() => _busy = true);
    final res = await widget.service.confirmAdult(value);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res.success) _adult = value;
    });
    if (!res.success) {
      ObsidianFeedback.showWarning(context, message: res.message ?? context.tr('terms.accept_failed', "That didn't save. Check your connection and try again."));
    }
  }

  Future<void> _test() async {
    setState(() {
      _busy = true;
      _status = context.tr('ai.external.testing', 'Testing connection...');
    });
    final res = await widget.service.testExternalConfig(_body());
    if (!mounted) return;
    final d = jsonMap(res.data);
    final ok = res.success && jsonBool(d['ok']);
    final why = jsonStr(d['error'], res.message ?? '');
    setState(() {
      _busy = false;
      _status = ok
          ? context.trArgs('ai.external.test_ok', 'Connected ({ms} ms)', {'ms': jsonStr(d['latencyMs'], '?')})
          : '${context.tr('ai.external.test_failed', 'Connection failed')}${why.isEmpty ? '' : ': $why'}';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return PortedError(message: _error!, onRetry: _load);
    final config = _config;
    if (config == null) return const PortedLoading();
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('provider-$_provider'),
          initialValue: _provider,
          isExpanded: true,
          decoration: InputDecoration(labelText: context.tr('ai.external.provider', 'Provider')),
          items: [for (final p in AiProvider.all) DropdownMenuItem(value: p.id, child: Text(p.label))],
          onChanged: _busy ? null : _pickProvider,
        ),
        gap,
        TextField(controller: _model, decoration: InputDecoration(labelText: context.tr('ai.external.model', 'Model')), autocorrect: false),
        gap,
        TextField(
            controller: _baseUrl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(labelText: context.tr('ai.external.base_url', 'API Base URL'))),
        gap,
        TextField(
          controller: _key,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: context.tr('ai.external.api_key', 'API Key'),
            hintText: config.configured && config.keyHint.isNotEmpty
                ? context.trArgs('ai.external.key_placeholder_saved', 'Saved ({hint}) - leave blank to keep', {'hint': config.keyHint})
                : context.tr('ai.external.key_placeholder', 'Paste your API key'),
          ),
        ),
        if (widget.team)
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(context.tr('agent.app.digest', 'Send admins a digest of automation runs')),
            value: _digest,
            onChanged: _busy ? null : (v) => setState(() => _digest = v),
          ),
        CheckboxListTile(
          key: const Key('ai-adult'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(
            context.tr('ai.external.adult_confirm',
                "I am 18 or older. You must be at least 18 to use an external AI API key, including your team's key and voice scouting."),
            style: const TextStyle(fontSize: 14),
          ),
          value: _adult,
          onChanged: _busy ? null : (v) => _setAdult(v ?? false),
        ),
        gap,
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(onPressed: _busy || !_adult ? null : _save, child: Text(context.tr('common.save', 'Save'))),
          if (!widget.team)
            OutlinedButton(
                onPressed: _busy || !_adult ? null : (!config.configured && _key.text.trim().isEmpty && _provider != 'custom') ? _promptForKey : _test,
                child: Text(context.tr('ai.external.test', 'Test Connection'))),
          if (config.configured)
            TextButton(
                onPressed: _busy ? null : _remove,
                style: TextButton.styleFrom(foregroundColor: ObsidianUITheme.errorRed),
                child: Text(context.tr('ai.external.remove', 'Remove'))),
        ]),
        if (_status != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_status!, style: TextStyle(fontSize: 13, color: muted))),
        const SizedBox(height: 10),
        Text(
          context.tr('agent.app.key_privacy',
              'The key is encrypted on your team\'s server and is not kept on this device. Questions and the scouting data they need are sent to the provider you pick.'),
          style: TextStyle(fontSize: 12, color: muted),
        ),
      ],
    );
  }

  /// The test button reads the key field when pressed, since typing in it doesn't rebuild the form.
  void _promptForKey() {
    if (_busy) return;
    if (_key.text.trim().isNotEmpty) {
      _test();
      return;
    }
    ObsidianFeedback.showWarning(context, message: context.tr('ai.external.key_placeholder', 'Paste your API key'));
  }
}
