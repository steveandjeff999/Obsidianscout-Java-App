import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../l10n/app_localizations.dart';
import '../services/guest_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'guest_scout_screen.dart';

/// Opens the guest link of [service], or asks for one when none is open. For people without an account, so it is only
/// offered on the sign-in screen.
Future<void> openGuestScouting(BuildContext context, GuestService service) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => service.isOpen ? GuestScoutScreen(service: service) : GuestLinkScreen(service: service),
      ),
    );

/// Asks for a guest link, shows which server it goes to, and asks for the PIN when it has one.
class GuestLinkScreen extends StatefulWidget {
  final GuestService service;

  /// Opens this link again, after its session ended.
  final GuestLinkAddress? again;

  const GuestLinkScreen({super.key, required this.service, this.again});

  @override
  State<GuestLinkScreen> createState() => _GuestLinkScreenState();
}

class _GuestLinkScreenState extends State<GuestLinkScreen> {
  final _link = TextEditingController();
  final _pin = TextEditingController();
  late GuestLinkAddress? _address = widget.again;
  late bool _askPin = widget.again != null;
  bool _busy = false;
  String? _error;

  bool get _canScan =>
      !kIsWeb &&
      const {TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS}.contains(defaultTargetPlatform);

  @override
  void dispose() {
    _link.dispose();
    _pin.dispose();
    super.dispose();
  }

  void _useLink(String text) {
    final address = GuestLinkAddress.parse(text);
    setState(() {
      _address = address;
      _askPin = false;
      _error = address == null ? context.tr('guest.app_not_a_link', "That isn't a guest link.") : null;
    });
  }

  Future<void> _scan() async {
    final text = await Navigator.of(context).push(MaterialPageRoute<String>(builder: (_) => const _GuestLinkScanner()));
    if (text != null && mounted) _useLink(text);
  }

  Future<void> _open() async {
    final address = _address;
    final pin = _pin.text.trim();
    if (address == null || _busy || (_askPin && pin.isEmpty)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final opened = await widget.service.open(address, pin: _askPin ? pin : null);
      if (!mounted) return;
      if (opened) {
        await Navigator.of(context)
            .pushReplacement(MaterialPageRoute<void>(builder: (_) => GuestScoutScreen(service: widget.service)));
        return;
      }
      setState(() => _askPin = true);
    } on GuestException catch (e) {
      if (!mounted) return;
      _pin.clear();
      setState(() => _error = e.status == 404
          ? context.tr('guest.app_unsupported', "This server doesn't offer guest links.")
          : e.offline
              ? context.tr('guest.network_error', "Couldn't reach the server.")
              : e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context));
    final primary = TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context));
    final address = _address;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('guest.start_title', 'Open a guest link'))),
      body: Container(
        decoration: ObsidianUITheme.getBackgroundDecoration(context),
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (address == null) ...[
                  TextField(
                    key: const Key('guest-link'),
                    controller: _link,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.url,
                    style: primary,
                    decoration: InputDecoration(
                      labelText: context.tr('guest.paste_label', 'Paste the link your team gave you'),
                      labelStyle: secondary,
                    ),
                    onSubmitted: _useLink,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('guest-link-next'),
                    onPressed: () => _useLink(_link.text),
                    child: Text(context.tr('guest.continue', 'Continue')),
                  ),
                  if (_canScan) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _scan,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: Text(context.tr('guest.app_scan', 'Scan its QR code')),
                    ),
                  ],
                ] else ...[
                  Text(context.tr('guest.app_opens_on', 'This link opens on'), style: secondary),
                  const SizedBox(height: 4),
                  Text(
                    address.host,
                    key: const Key('guest-link-host'),
                    textDirection: TextDirection.ltr,
                    style: primary.copyWith(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr('guest.app_check_host', 'Only continue if you got it from someone you know on the team.'),
                    style: secondary,
                  ),
                  if (_askPin) ...[
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('guest-pin'),
                      controller: _pin,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      autocorrect: false,
                      enableSuggestions: false,
                      maxLength: 12,
                      style: primary,
                      decoration: InputDecoration(
                        labelText: context.tr('guest.pin_label', 'PIN from the team'),
                        labelStyle: secondary,
                        counterText: '',
                      ),
                      onSubmitted: (_) => _open(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    key: const Key('guest-open'),
                    onPressed: _busy ? null : _open,
                    child: Text(context.tr('guest.open', 'Open')),
                  ),
                  if (widget.again == null)
                    TextButton(
                      onPressed: _busy ? null : () => setState(() {
                                _address = null;
                                _askPin = false;
                                _error = null;
                              }),
                      child: Text(context.tr('guest.app_other_link', 'Use another link')),
                    ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, key: const Key('guest-error'), style: const TextStyle(color: ObsidianUITheme.errorRed)),
                ],
                const SizedBox(height: 20),
                Text(
                  context.tr('guest.privacy_note', "Don't enter anyone's name or other personal details while scouting."),
                  style: secondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gives back the first QR code that is a guest link.
class _GuestLinkScanner extends StatefulWidget {
  const _GuestLinkScanner();

  @override
  State<_GuestLinkScanner> createState() => _GuestLinkScannerState();
}

class _GuestLinkScannerState extends State<_GuestLinkScanner> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _found = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_found) return;
    for (final code in capture.barcodes) {
      final text = code.rawValue;
      if (text == null || GuestLinkAddress.parse(text) == null) continue;
      _found = true;
      Navigator.of(context).pop(text);
      return;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('guest.app_scan', 'Scan its QR code'))),
        body: MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                context.tr('guest.app_no_camera', "The camera can't be used. Paste the link instead."),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
}
