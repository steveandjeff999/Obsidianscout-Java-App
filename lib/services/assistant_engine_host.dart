import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_windows/webview_windows.dart' as win_wv;

/// The hidden browser the site's assistant tools run in. The page gets no session cookie and can't leave its address.
abstract class AssistantEngineHost {
  /// Whether this device has a web view to run it in. Elsewhere the Assistant opens in the browser.
  static bool get supported =>
      !kIsWeb &&
      const {TargetPlatform.android, TargetPlatform.iOS, TargetPlatform.macOS, TargetPlatform.windows}.contains(defaultTargetPlatform);

  static AssistantEngineHost create() =>
      defaultTargetPlatform == TargetPlatform.windows ? _WindowsHost() : _MobileHost();

  /// Loads [page]. [onMessage] gets each decoded message from it; [onFailed] means the page is gone or never came.
  Future<void> start(Uri page, void Function(Map<String, dynamic> message) onMessage, void Function(String reason) onFailed);

  Future<void> runScript(String script);

  /// Must stay in the widget tree while the engine is used: iOS pauses the scripts of a web view that isn't shown.
  Widget? get view;

  Future<void> dispose();
}

Map<String, dynamic>? _decode(Object? raw) {
  try {
    final value = raw is String ? jsonDecode(raw) : raw;
    return value is Map ? Map<String, dynamic>.from(value) : null;
  } catch (_) {
    return null;
  }
}

class _MobileHost implements AssistantEngineHost {
  WebViewController? _controller;

  @override
  Future<void> start(Uri page, void Function(Map<String, dynamic>) onMessage, void Function(String) onFailed) async {
    final controller = WebViewController();
    _controller = controller;
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.addJavaScriptChannel('ObsidianEngineHost', onMessageReceived: (m) {
      final message = _decode(m.message);
      if (message != null) onMessage(message);
    });
    await controller.setNavigationDelegate(NavigationDelegate(
      onNavigationRequest: (r) => r.isMainFrame && r.url == page.toString() ? NavigationDecision.navigate : NavigationDecision.prevent,
      onWebResourceError: (e) {
        if (e.isForMainFrame ?? false) onFailed(e.description);
      },
      onHttpError: (e) {
        if (e.request?.uri == page) onFailed('HTTP ${e.response?.statusCode}');
      },
    ));
    await controller.loadRequest(page);
  }

  @override
  Future<void> runScript(String script) async => _controller?.runJavaScript(script);

  @override
  Widget? get view => _controller == null ? null : WebViewWidget(controller: _controller!);

  @override
  Future<void> dispose() async {
    final c = _controller;
    _controller = null;
    if (c == null) return;
    try {
      await c.removeJavaScriptChannel('ObsidianEngineHost');
      await c.loadHtmlString('');
    } catch (_) {/* already gone */}
  }
}

class _WindowsHost implements AssistantEngineHost {
  win_wv.WebviewController? _controller;
  final List<StreamSubscription<dynamic>> _subs = [];

  @override
  Future<void> start(Uri page, void Function(Map<String, dynamic>) onMessage, void Function(String) onFailed) async {
    final controller = win_wv.WebviewController();
    await controller.initialize();
    _controller = controller;
    await controller.setPopupWindowPolicy(win_wv.WebviewPopupWindowPolicy.deny);
    _subs
      ..add(controller.webMessage.listen((m) {
        final message = _decode(m);
        if (message != null) onMessage(message);
      }))
      ..add(controller.onLoadError.listen((e) => onFailed('$e')))
      ..add(controller.url.listen((url) {
        // This plugin can't refuse a navigation, so leaving the page ends the engine instead.
        if (url != 'about:blank' && url != page.toString()) onFailed('The page moved to another address.');
      }));
    await controller.loadUrl(page.toString());
  }

  @override
  Future<void> runScript(String script) async => _controller?.executeScript(script);

  @override
  Widget? get view => null; // runs without being shown

  @override
  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    final c = _controller;
    _controller = null;
    await c?.dispose();
  }
}
