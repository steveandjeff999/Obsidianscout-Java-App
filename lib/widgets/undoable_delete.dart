import 'dart:async';
import 'package:flutter/widgets.dart';
import '../l10n/app_localizations.dart';
import 'obsidian_feedback.dart';

/// A small deletion that waits a few seconds with an Undo button before the server is told, in place of asking first.
/// Until then the screen hides the item: lists filter with [isPending] whenever they load.
/// Leaving the screen doesn't stop it, or take the Undo button away. Putting the app in the background or signing out
/// carries the deletion out straight away. When the session has ended it can't be, so [cancelAll] brings the item back.
class UndoableDelete {
  UndoableDelete._(this._key, this._commit, this._onChanged, this._failedTitle);

  static const Duration window = Duration(seconds: 7);
  static final Map<String, UndoableDelete> _open = {};
  static AppLifecycleListener? _lifecycle;

  final String _key;
  final Future<String?> Function() _commit;
  final VoidCallback _onChanged;
  final String _failedTitle;
  Timer? _timer;
  Future<void>? _running;

  static bool isPending(String key) => _open.containsKey(key);

  /// [commit] tells the server and returns null, or what went wrong. [onChanged] runs when the item should be drawn
  /// again (undone or failed) and once it is really gone; it may run after the screen has closed.
  static void start(
    BuildContext context, {
    required String key,
    required String message,
    required Future<String?> Function() commit,
    required VoidCallback onChanged,
  }) {
    if (_open.containsKey(key)) return;
    unawaited(flush()); // the new message takes the place of the last one, and its Undo button with it
    _lifecycle ??= AppLifecycleListener(onHide: flush, onDetach: flush);
    final item = UndoableDelete._(key, commit, onChanged, context.tr('undo.failed', 'Not deleted'));
    _open[key] = item;
    item._timer = Timer(window, item._finish);
    ObsidianFeedback.showUndo(context, message: message, duration: window, onUndo: item._undo);
    onChanged();
  }

  /// Carries out everything still waiting. Await it before changing accounts, so nothing goes to the wrong one.
  static Future<void> flush() => Future.wait([for (final item in List.of(_open.values)) item._finish()]);

  /// Gives up everything still waiting, saying [reason]. For a session that has ended: the server would refuse the
  /// deletion now, and after the next sign-in it could go to another account.
  static void cancelAll(String reason) {
    for (final item in List.of(_open.values)) {
      if (item._running != null) continue;
      ObsidianFeedback.showError(null, title: item._failedTitle, message: reason);
      item._undo();
    }
  }

  void _undo() {
    if (_running != null || !identical(_open[_key], this)) return;
    _timer?.cancel();
    _open.remove(_key);
    _onChanged();
  }

  Future<void> _finish() => _running ??= _run();

  Future<void> _run() async {
    _timer?.cancel();
    String? error;
    try {
      error = await _commit();
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    }
    _open.remove(_key);
    if (error != null) ObsidianFeedback.showError(null, title: _failedTitle, message: error);
    _onChanged();
  }
}
