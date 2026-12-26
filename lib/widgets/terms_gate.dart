import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/age_check.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'age_block.dart';

/// Opens the server's own terms or privacy page: each server's operator has their own.
Future<void> openLegalPage(String serverUrl, String page) async {
  final uri = Uri.tryParse('${serverUrl.trim().replaceAll(RegExp(r'/+$'), '')}/$page');
  if (uri == null || !uri.hasScheme) return;
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    await launchUrl(uri, mode: LaunchMode.platformDefault);
  }
}

/// Links to the Terms of Service and Privacy Policy of the server at [serverUrl].
class LegalLinks extends StatelessWidget {
  final String Function() serverUrl;

  const LegalLinks({super.key, required this.serverUrl});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        TextButton(
          onPressed: () => openLegalPage(serverUrl(), 'terms'),
          child: Text(context.tr('terms.terms_link', 'Terms of Service')),
        ),
        TextButton(
          onPressed: () => openLegalPage(serverUrl(), 'privacy'),
          child: Text(context.tr('terms.privacy_link', 'Privacy Policy')),
        ),
      ],
    );
  }
}

/// Text of the agreement checkbox in [TermsGateDialog].
String termsAgreementText(BuildContext context) => context.tr(
      'terms.agree',
      "I agree to the Terms of Service and Privacy Policy. If I'm under 18, my parent or guardian agrees too.",
    );

/// Asks a signed-in user to accept the server's current terms. It can't be dismissed: accept or sign out.
class TermsGateDialog extends StatefulWidget {
  final ApiService apiService;
  final VoidCallback onSignOut;

  const TermsGateDialog({super.key, required this.apiService, required this.onSignOut});

  @override
  State<TermsGateDialog> createState() => _TermsGateDialogState();
}

class _TermsGateDialogState extends State<TermsGateDialog> {
  int? _age;
  bool _blocked = false;
  bool _agreed = false;
  bool _saving = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    AgeCheck.isBlocked(_scope).then((blocked) {
      if (mounted && blocked) setState(() => _blocked = true);
    });
    widget.apiService.termsRequiredNotifier.addListener(_closeWhenSettled);
  }

  @override
  void dispose() {
    widget.apiService.termsRequiredNotifier.removeListener(_closeWhenSettled);
    super.dispose();
  }

  String get _scope => widget.apiService.currentAccountId ?? 'account';

  /// Accepted, signed out, or switched to an account that already accepted.
  void _closeWhenSettled() {
    if (!mounted || widget.apiService.termsRequiredNotifier.value) return;
    // Remove this dialog itself: a notification may have opened something above it.
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) Navigator.of(context).removeRoute(route);
  }

  Future<void> _accept() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    if (!await AgeCheck.passes(_scope, _age!)) {
      if (mounted) {
        setState(() {
          _saving = false;
          _blocked = true;
        });
      }
      return;
    }
    final accepted = await widget.apiService.acceptTerms();
    if (!mounted || accepted) return;
    setState(() {
      _saving = false;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final textColor = ObsidianUITheme.getPrimaryTextColor(context);
    return PopScope(
      canPop: false,
      child: AlertDialog(
        backgroundColor: ObsidianUITheme.getSurfaceColor(context),
        scrollable: true,
        title: Text(context.tr('terms.gate_title', 'Please accept our terms'), style: TextStyle(color: textColor)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr(
                'terms.gate_intro',
                "To keep using ObsidianScout, read and accept the Terms of Service and Privacy Policy. In short: you use it at your own risk, and to the fullest extent the law allows, the people who run it aren't responsible for anything that happens because of it.",
              ),
              style: TextStyle(color: textColor),
            ),
            LegalLinks(serverUrl: () => widget.apiService.currentServerUrl),
            DropdownButtonFormField<int>(
              key: ValueKey('terms-age-$_blocked'),
              initialValue: _age,
              isExpanded: true,
              dropdownColor: ObsidianUITheme.getSurfaceColor(context),
              style: TextStyle(color: textColor),
              decoration: InputDecoration(
                labelText: context.tr('register.age', 'Your age'),
                helperText: context.tr(
                  'register.age_note',
                  "Your age stays on this device. It is not sent to or stored on our servers, and is only used to follow children's privacy laws.",
                ),
                helperMaxLines: 5,
              ),
              items: ageMenuItems(context),
              onChanged: _saving ? null : (age) => setState(() => _age = age),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _agreed,
              onChanged: _saving ? null : (value) => setState(() => _agreed = value ?? false),
              title: Text(termsAgreementText(context), style: TextStyle(color: textColor, fontSize: 14)),
            ),
            if (_blocked)
              AgeBlockHelp(
                apiService: widget.apiService,
                scope: _scope,
                message: context.tr(
                  'terms.age_blocked',
                  "You can't use this account because it would violate our Terms of Service. A parent or guardian can contact us to have it deleted.",
                ),
                serverUrl: () => widget.apiService.currentServerUrl,
                onCleared: () => setState(() {
                  _blocked = false;
                  _age = null;
                }),
              ),
            if (_failed)
              Text(
                context.tr('terms.accept_failed', "That didn't save. Check your connection and try again."),
                style: const TextStyle(color: ObsidianUITheme.errorRed),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : widget.onSignOut,
            child: Text(context.tr('terms.sign_out', 'Sign out')),
          ),
          FilledButton(
            onPressed: _agreed && _age != null && !_saving ? _accept : null,
            child: Text(context.tr('terms.accept', 'Accept and continue')),
          ),
        ],
      ),
    );
  }
}
