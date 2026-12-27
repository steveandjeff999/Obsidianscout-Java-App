import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../services/age_check.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'terms_gate.dart';

/// Adds the slashes while someone types MM/DD/YYYY, so a number keyboard is enough.
class _DateFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    // Typed slashes are kept, so 5/7/2009 works as well as 05072009. Deleting and edits in the middle are left alone.
    var text = newValue.text.replaceAll(RegExp(r'[^0-9/]'), '');
    if (text.length > 10) return oldValue;
    final adding = !oldValue.text.startsWith(text);
    if (adding && RegExp(r'^\d{3,}$').hasMatch(text)) text = '${text.substring(0, 2)}/${text.substring(2)}';
    if (adding) {
      text = text.replaceFirstMapped(RegExp(r'^(\d{1,2}/\d{2})(\d+)$'), (match) => '${match[1]}/${match[2]}');
    }
    if (text == newValue.text) return newValue;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Birth date for signing up and accepting the terms. Read it with [AgeCheck.parse].
class BirthDateField extends StatelessWidget {
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  const BirthDateField({super.key, required this.controller, this.enabled = true, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context));
    return TextFormField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      keyboardType: TextInputType.datetime,
      autocorrect: false,
      enableSuggestions: false,
      // Digits and slashes read left to right in every language.
      textDirection: TextDirection.ltr,
      inputFormatters: [_DateFormatter()],
      style: TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context)),
      decoration: InputDecoration(
        labelText: '${context.tr('register.birth_date', 'Birth date')} (MM/DD/YYYY)',
        labelStyle: secondary,
        prefixIcon: Icon(Icons.cake_outlined, color: secondary.color),
        helperText: context.tr(
          'register.birth_date_note',
          "Your birth date is sent to our server to check your age, then discarded. We don't store it, and it's only used to follow privacy laws.",
        ),
        helperMaxLines: 5,
        helperStyle: secondary,
      ),
      validator: (text) =>
          AgeCheck.parse(text ?? '') == null ? context.tr('register.birth_date_missing', 'Enter your birth date') : null,
    );
  }
}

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
        content: Text(context.tr('age_block.done', 'Reactivated. Enter your birth date and try again.')),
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
        const SizedBox(height: 8),
        Text(
          context.tr('age_block.meanwhile', 'You can still look at public data. If your team gave you a guest link, open it.'),
          style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context)),
        ),
      ],
    );
  }
}
