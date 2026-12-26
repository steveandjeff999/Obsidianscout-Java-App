import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/age_check.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'terms_gate.dart';

/// The ages to pick from, for signing up and accepting the terms.
List<DropdownMenuItem<int>> ageMenuItems(BuildContext context) => [
      for (var age = 9; age <= 18; age++)
        DropdownMenuItem(
          value: age,
          child: Text(switch (age) {
            9 => context.tr('register.age_youngest', '9 or younger'),
            18 => context.tr('register.age_adult', '18 or older'),
            _ => '$age',
          }),
        ),
    ];

/// Shown to someone the age check has blocked: [message], a link to the server's contact page, and a box for the
/// one-time reactivation code a superadmin can send them.
class AgeBlockHelp extends StatefulWidget {
  final ApiService apiService;
  final String scope;
  final String message;
  final String Function() serverUrl;
  final VoidCallback onCleared;

  const AgeBlockHelp({
    super.key,
    required this.apiService,
    required this.scope,
    required this.message,
    required this.serverUrl,
    required this.onCleared,
  });

  @override
  State<AgeBlockHelp> createState() => _AgeBlockHelpState();
}

class _AgeBlockHelpState extends State<AgeBlockHelp> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // On a phone this appears below the part of the form being looked at.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 200));
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _use() async {
    final code = _code.text.trim();
    if (code.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.apiService.useReactivationCode(code, serverUrl: widget.serverUrl());
    if (result.success) await AgeCheck.clear(widget.scope);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!result.success) {
        _error = result.message ?? context.tr('terms.accept_failed', "That didn't save. Check your connection and try again.");
      }
    });
    if (!result.success) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(context.tr('age_block.done', 'Reactivated. Choose your age and try again.')),
        backgroundColor: ObsidianUITheme.successGreen,
      ),
    );
    widget.onCleared();
  }

  @override
  Widget build(BuildContext context) {
    const red = TextStyle(color: ObsidianUITheme.errorRed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 8),
        Text(widget.message, style: red),
        const SizedBox(height: 8),
        Text(
          context.tr('age_block.help', 'Think this is a mistake? Contact us and ask for a reactivation code.'),
          style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context)),
        ),
        TextButton(
          onPressed: () => openLegalPage(widget.serverUrl(), 'contact'),
          child: Text(context.tr('login.contact_us', 'Contact Us')),
        ),
        TextField(
          key: const Key('age-block-code'),
          controller: _code,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          style: TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context)),
          decoration: InputDecoration(labelText: context.tr('age_block.code', 'Reactivation code')),
          onSubmitted: (_) => _use(),
        ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _busy ? null : _use, child: Text(context.tr('age_block.use', 'Reactivate'))),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: red)),
      ],
    );
  }
}
