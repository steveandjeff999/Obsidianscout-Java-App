import 'dart:async';
import 'dart:ui' show CheckedState, SemanticsAction, Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Marks the pane the assistant works in. It sees nothing outside it, except a dialog that its own tap opened.
const String kAppPageSemantics = 'obsidian-app-page';

/// Marks the control panel. The assistant never sees it, so it can't answer its own permission or confirmation.
const String kScreenControlSemantics = 'obsidian-screen-control';

/// Opens the app's pages for the assistant. The shell supplies one.
abstract class AppScreenNavigator {
  /// The website's address for the page on screen, such as `/pick-list`.
  String get currentPath;
  String get currentTitle;

  /// Opens the page for a website address. Throws [ScreenControlException] when there is none or it isn't allowed.
  Future<void> open(String path);
}

class ScreenControlException implements Exception {
  final String message;
  const ScreenControlException(this.message);
  @override
  String toString() => message;
}

/// One thing on screen the assistant can use.
class ScreenItem {
  final int nodeId;
  final String tag;
  final String type;
  final String label;
  final String? value;
  final bool? checked;
  final bool disabled;
  final Rect rect;

  /// What a tap does here, when it isn't a tap: scroll items.
  final SemanticsAction? scroll;
  const ScreenItem(
      {required this.nodeId, required this.tag, this.type = '', required this.label, this.value, this.checked, this.disabled = false, required this.rect, this.scroll});

  Map<String, dynamic> toJson(String ref) => {
        'ref': ref,
        'tag': tag,
        if (type.isNotEmpty) 'type': type,
        'label': label,
        if (value != null && value!.isNotEmpty) 'value': value,
        if (checked != null) 'checked': checked,
        if (disabled) 'disabled': true,
      };
}

class ScreenContent {
  final List<ScreenItem> items;
  final List<String> headings;
  final List<String> text;

  /// Whether this is the pane. False means something, such as a dialog, covers the app.
  final bool inPane;
  const ScreenContent(this.items, this.headings, this.text, {this.inPane = false});

  String get _signature => [for (final i in items) '${i.nodeId}${i.label}${i.value}${i.checked}', ...headings, ...text].join('|');
}

String _flat(String s, [int max = 120]) {
  final one = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return one.length > max ? '${one.substring(0, max)}…' : one;
}

/// Reads what is on screen from the accessibility tree, the same information a screen reader gets.
ScreenContent readScreen() {
  final items = <ScreenItem>[];
  final headings = <String>[];
  final text = <String>[];
  final view = RendererBinding.instance.renderViews.firstOrNull;
  final root = view?.owner?.semanticsOwner?.rootSemanticsNode;
  if (view == null || root == null) return ScreenContent(items, headings, text);
  final ratio = view.flutterView.devicePixelRatio;

  List<SemanticsNode> children(SemanticsNode n) => n.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder);

  bool hasPane(SemanticsNode n) => n.identifier == kAppPageSemantics || children(n).any(hasPane);
  final pane = hasPane(root);

  String labelInside(SemanticsNode n) {
    final d = n.getSemanticsData();
    final own = [d.label, d.tooltip].where((s) => s.trim().isNotEmpty).firstOrNull;
    if (own != null) return own;
    return children(n).map(labelInside).where((s) => s.isNotEmpty).take(3).join(' ');
  }

  void walk(SemanticsNode n, Matrix4 parent, bool inside) {
    if (n.isMergedIntoParent || n.identifier == kScreenControlSemantics) return;
    final m = n.transform == null ? parent : parent.multiplied(n.transform!);
    if (!inside && n.identifier != kAppPageSemantics) {
      for (final c in children(n)) {
        walk(c, m, false);
      }
      return;
    }
    final d = n.getSemanticsData();
    final f = d.flagsCollection;
    final physical = MatrixUtils.transformRect(m, n.rect);
    final rect = Rect.fromLTRB(physical.left / ratio, physical.top / ratio, physical.right / ratio, physical.bottom / ratio);
    final canTap = d.hasAction(SemanticsAction.tap);
    final slider = f.isSlider || ((d.hasAction(SemanticsAction.increase) || d.hasAction(SemanticsAction.decrease)) && !canTap);

    if (f.isTextField || slider || canTap || f.isButton) {
      final raw = [d.label, d.tooltip, labelInside(n), d.hint].where((s) => s.trim().isNotEmpty).firstOrNull ?? '';
      final (String tag, String type) = f.isTextField
          ? ('input', f.isObscured ? 'password' : 'text')
          : slider
              ? ('input', 'range')
              : f.isChecked != CheckedState.none || f.isToggled != Tristate.none
                  ? ('input', f.isInMutuallyExclusiveGroup ? 'radio' : 'checkbox')
                  : (f.isLink ? 'a' : 'button', '');
      final bool? checked = f.isChecked != CheckedState.none
          ? f.isChecked == CheckedState.isTrue
          : f.isToggled != Tristate.none
              ? f.isToggled == Tristate.isTrue
              : f.isSelected == Tristate.isTrue
                  ? true
                  : null;
      items.add(ScreenItem(
        nodeId: n.id,
        tag: tag,
        type: type,
        label: _flat(raw),
        value: f.isObscured ? (d.value.isEmpty ? '' : '[redacted]') : _flat(d.value),
        checked: checked,
        disabled: f.isEnabled == Tristate.isFalse || (!f.isTextField && !slider && !canTap) || (f.isTextField && f.isReadOnly),
        rect: rect,
      ));
    } else if (d.label.trim().isNotEmpty) {
      final line = _flat([d.label, d.value].where((s) => s.trim().isNotEmpty).join(' '), 160);
      (f.isHeader ? headings : text).add(line);
    }
    for (final (action, name) in const [
      (SemanticsAction.scrollUp, 'Scroll down'),
      (SemanticsAction.scrollDown, 'Scroll up'),
      (SemanticsAction.scrollLeft, 'Scroll right'),
      (SemanticsAction.scrollRight, 'Scroll left'),
    ]) {
      if (d.hasAction(action)) items.add(ScreenItem(nodeId: n.id, tag: 'button', type: 'scroll', label: name, rect: rect, scroll: action));
    }
    if (n.mergeAllDescendantsIntoThisNode) return;
    for (final c in children(n)) {
      walk(c, m, true);
    }
  }

  walk(root, Matrix4.identity(), !pane);
  return ScreenContent(items, headings.take(15).toList(), text.take(60).toList(), inPane: pane);
}

/// Words that save, send, delete or otherwise change something, in the app's four languages. A match waits for the
/// user's yes.
const Set<String> _writeWords = {
  'save', 'delete', 'remove', 'reset', 'clear', 'submit', 'apply', 'publish', 'send', 'purge', 'confirm', 'create', 'import', 'upload', 'restore', 'withdraw', 'reject', //
  'guardar', 'eliminar', 'borrar', 'quitar', 'reiniciar', 'restablecer', 'limpiar', 'enviar', 'aplicar', 'publicar', 'confirmar', 'crear', 'importar', 'subir', 'restaurar', 'retirar', 'rechazar', //
  'שמור', 'שמירה', 'מחק', 'מחיקה', 'הסר', 'הסרה', 'איפוס', 'אפס', 'נקה', 'שלח', 'שליחה', 'החל', 'פרסם', 'צור', 'ייבא', 'ייבוא', 'העלה', 'שחזר', 'דחה', //
  'kaydet', 'sil', 'kaldır', 'sıfırla', 'temizle', 'gönder', 'uygula', 'yayınla', 'oluştur', 'yükle', 'aktar', 'reddet', //
  // Wipe, block, revoke, leave, merge, replace and the like.
  'wipe', 'erase', 'block', 'unblock', 'ban', 'kick', 'revoke', 'leave', 'merge', 'replace', 'overwrite', 'discard', 'forget', 'disconnect', 'disable', //
  'accept', 'decline', 'deny', 'invite', 'update', 'rename', 'post', 'share', 'assign', 'undo', 'rollover', 'execute', 'install', 'reinstall', 'deploy', 'regenerate', 'restart', //
  'bloquear', 'desbloquear', 'revocar', 'salir', 'abandonar', 'combinar', 'fusionar', 'reemplazar', 'sobrescribir', 'descartar', 'olvidar', 'desconectar', 'desactivar', //
  'aceptar', 'denegar', 'invitar', 'actualizar', 'renombrar', 'compartir', 'asignar', 'autoasignar', 'deshacer', 'ejecutar', 'instalar', 'reinstalar', 'desplegar', 'regenerar', //
  'חסום', 'חסימה', 'בטל', 'עזוב', 'מיזוג', 'מזג', 'החלפה', 'החלף', 'מחיקת', 'שכח', 'ניתוק', 'נתק', 'השבת', 'דחיית', 'הזמן', 'עדכן', 'פרסום', 'שתף', 'הקצאת', 'בצע', 'הרץ', 'התקן', //
  'engelle', 'ayrıl', 'birleştir', 'değiştir', 'vazgeç', 'unut', 'kabul', 'davet', 'güncelle', 'paylaş', 'ata', 'gerçekleştir', 'kur', //
};

/// The same, where one word alone would also match harmless labels such as "Cancel", "Season" or "Migration".
final RegExp _writePhrases = RegExp(
    r'new season|nueva temporada|עונה חדשה|yeni sezon|'
    r'start migration|iniciar migraci[oó]n|התחל (מיגרציה|הגירה)|göçü başlat|'
    r'run now|שנה שם|iptal et|geri al|bağlantıyı kes|devre dışı|yeniden (adland[ıi]r|başlat)|[sş]imdi [cç]al[ıi][sş]t[ıi]r',
    unicode: true);

/// "Post-Match" is a phase of an event, not a button that posts.
final RegExp _postMatch = RegExp(r'post[\s-]*match');

/// Approving a draft is a person's decision, so it always asks, even when hands-free.
const Set<String> _approveWords = {'approve', 'aprobar', 'אשר', 'אישור', 'onayla'};
final RegExp _signOut = RegExp(r'log\s*out|sign\s*out|cerrar sesi[oó]n|התנתק|çıkış', caseSensitive: false);

/// Lower case. A Turkish capital İ would otherwise become two characters and match nothing.
String _lower(String s) => s.replaceAll('İ', 'i').toLowerCase();
Set<String> _words(String s) => _lower(s).split(RegExp(r'[^\p{L}]+', unicode: true)).toSet();
bool isSignOutLabel(String label) => _signOut.hasMatch(label);
bool isApproveLabel(String label) => _words(label).any(_approveWords.contains);

/// Whether a tap may change something. A control without a name counts, as nobody can tell what it does.
bool isWriteLabel(String label) =>
    label.isEmpty ||
    isApproveLabel(label) ||
    _words(_lower(label).replaceAll(_postMatch, ' ')).any(_writeWords.contains) ||
    _writePhrases.hasMatch(_lower(label));

class ScreenPermission {
  final String reason;
  final String path;
  const ScreenPermission(this.reason, this.path);
}

/// The website's Live Web UI Control for the app's own screens, which open in a pane next to the chat. After the user
/// allows it, the assistant can read the pane, open pages, tap, type and choose options. Each target is highlighted first, taps that save or delete ask
/// first, and [stop] ends it at once.
class ScreenControl extends ChangeNotifier {
  final AppScreenNavigator navigator;

  /// Tells the assistant's page whether control is on.
  final void Function(bool active)? onActive;
  final Duration highlightTime;
  ScreenControl(this.navigator, {this.onActive, this.highlightTime = const Duration(milliseconds: 450)});

  bool _active = false;
  bool _open = false;
  bool _confirmWrites = true;
  int _session = 0;
  bool _disposed = false;
  SemanticsHandle? _semantics;
  Map<String, ScreenItem> _refs = {};

  /// The dialog over the app came from the assistant's own tap, so it may go on in there.
  bool _ownDialog = false;
  Completer<bool>? _allowed;
  Completer<bool>? _confirmed;

  bool get active => _active;

  /// Whether the pane is up: while control is on, and after a stop until the user closes it.
  bool get open => _open;
  String status = '';
  final List<String> log = [];
  ScreenPermission? permission;

  /// The label of the tap waiting for a yes.
  String? confirming;

  /// What is being used right now, in the window's coordinates.
  ({Rect rect, String label})? highlight;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _note(String line) {
    log.add(line);
    if (log.length > 100) log.removeAt(0);
  }

  /// One call from the assistant.
  Future<Object?> handle(String op, Map<String, dynamic> args) async {
    String arg(String k) => '${args[k] ?? ''}'.trim();
    if (op == 'close') {
      dismiss();
      return null;
    }
    if (op == 'request') return _request(arg('reason'), arg('path'));
    if (!_active) throw const ScreenControlException('App control is not active. Call request_ui_control first.');
    final session = _session;
    void alive() {
      if (session != _session) throw const ScreenControlException('App control was stopped by the user.');
    }

    switch (op) {
      case 'navigate':
        return _navigate(arg('path'), alive);
      case 'snapshot':
        await _settle(alive, max: const Duration(milliseconds: 600));
        return _snapshot();
      case 'wait':
        final ms = ((args['ms'] as num?)?.toInt() ?? 800).clamp(200, 3000);
        await Future<void>.delayed(Duration(milliseconds: ms));
        alive();
        return {'waited_ms': ms, 'snapshot': _snapshot()};
      case 'click':
        return _click(arg('target'), alive);
      case 'type':
        return _type(arg('target'), '${args['text'] ?? ''}', args['clear'] != false, alive);
      case 'select':
        return _select(arg('target'), arg('value'), alive);
    }
    throw ScreenControlException('Unknown action: $op');
  }

  // ------------------------------------------------------------------ permission

  Future<Object?> _request(String reason, String path) async {
    _cancelWaiting();
    final session = ++_session;
    permission = ScreenPermission(reason.isEmpty ? 'Open the app\'s pages for you.' : reason, path.isEmpty ? '/dashboard' : path);
    final asked = _allowed = Completer<bool>();
    _changed();
    if (!await asked.future || session != _session) return {'granted': false};
    _active = true;
    _open = true;
    _semantics ??= SemanticsBinding.instance.ensureSemantics();
    log.clear();
    onActive?.call(true);
    final snapshot = await _navigate(path.isEmpty ? '/dashboard' : path, () {
      if (session != _session) throw const ScreenControlException('App control was stopped by the user.');
    });
    return {'granted': true, 'confirmWrites': _confirmWrites, 'snapshot': snapshot};
  }

  void answerPermission(bool allow, {bool confirmWrites = true}) {
    final asked = _allowed;
    if (asked == null) return;
    _allowed = null;
    permission = null;
    _confirmWrites = confirmWrites;
    if (!allow) _setActive(false);
    _changed();
    asked.complete(allow);
  }

  void answerConfirm(bool yes) {
    final c = _confirmed;
    _confirmed = null;
    confirming = null;
    _changed();
    c?.complete(yes);
  }

  void _cancelWaiting() {
    final a = _allowed, c = _confirmed;
    _allowed = _confirmed = null;
    permission = null;
    confirming = null;
    a?.complete(false);
    c?.complete(false);
  }

  /// The question ended, so nothing is left to wait for. Permission stays for the next one.
  void cancelWaiting() {
    if (_allowed == null && _confirmed == null) return;
    _cancelWaiting();
    _changed();
  }

  /// Takes the permission back at once.
  void stop() => _end('Stopped by you.');

  /// Stops and puts the pane away.
  void dismiss() {
    _end('Closed.');
    _open = false;
    _changed();
  }

  void _setActive(bool on) {
    if (_active == on) return;
    _active = on;
    onActive?.call(on);
  }

  void _end(String line) {
    _session++;
    if (_active) _note(line);
    _setActive(false);
    highlight = null;
    status = '';
    _refs = {};
    _ownDialog = false;
    _cancelWaiting();
    _semantics?.dispose();
    _semantics = null;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    _end('Closed.');
    super.dispose();
  }

  // ------------------------------------------------------------------ reading

  /// Waits until the screen has something on it and has stopped changing.
  Future<void> _settle(void Function() alive, {Duration min = Duration.zero, Duration max = const Duration(seconds: 3)}) async {
    var waited = Duration.zero;
    var last = '';
    const step = Duration(milliseconds: 150);
    while (waited < max) {
      SchedulerBinding.instance.scheduleFrame();
      await Future<void>.delayed(step);
      waited += step;
      alive();
      final now = readScreen();
      final sign = now._signature;
      if (waited >= min && sign == last && (now.items.isNotEmpty || now.text.isNotEmpty)) return;
      last = sign;
    }
  }

  Map<String, dynamic> _snapshot() {
    final s = _read();
    _refs = {};
    return {
      'path': navigator.currentPath,
      'title': navigator.currentTitle,
      'headings': [if (!s.inPane) 'A dialog is open over the page.', ...s.headings],
      'text': s.text,
      'elements': [
        for (final (i, item) in s.items.take(95).indexed) (_refs['e${i + 1}'] = item).toJson('e${i + 1}'),
      ],
    };
  }

  /// What the assistant may see and use now: its pane, or the dialog its own tap opened. Anything else over the app,
  /// such as the chat's own menu, is the user's.
  ScreenContent _read() {
    final s = readScreen();
    if (s.inPane) {
      _ownDialog = false;
    } else if (!_ownDialog) {
      throw const ScreenControlException('The user has another window open over the page. Call ui_wait, or ask them to close it.');
    }
    return s;
  }

  /// Runs a tap and remembers whether it opened a dialog over the app.
  Future<void> _acting(Future<void> Function() act) async {
    final before = _read().inPane;
    await act();
    if (before && !readScreen().inPane) _ownDialog = true;
  }

  ScreenItem _find(String target) {
    if (target.isEmpty) throw const ScreenControlException('Target is required.');
    final items = _read().items;
    final ref = _refs[target];
    if (ref != null) {
      final same = items.where((i) => i.nodeId == ref.nodeId && i.scroll == ref.scroll).firstOrNull ??
          items.where((i) => i.label == ref.label && i.tag == ref.tag && i.type == ref.type).firstOrNull;
      if (same != null) return same;
    } else {
      final low = target.toLowerCase();
      final hit = items.where((i) => i.label.toLowerCase() == low).firstOrNull ?? items.where((i) => i.label.toLowerCase().contains(low)).firstOrNull;
      if (hit != null) return hit;
    }
    throw ScreenControlException(
        'Could not find "$target" on this screen. Call ui_snapshot to see what is there, or click "Scroll down" for more.');
  }

  // ------------------------------------------------------------------ acting

  void _perform(ScreenItem item, SemanticsAction action, [Object? args]) =>
      RendererBinding.instance.renderViews.first.owner?.semanticsOwner?.performAction(item.nodeId, action, args);

  /// Brings the target on screen and shows the user what is about to happen.
  Future<ScreenItem> _show(ScreenItem item, String label, void Function() alive) async {
    if (item.disabled) throw ScreenControlException('"${item.label}" is turned off right now.');
    if (item.scroll == null) {
      _perform(item, SemanticsAction.showOnScreen);
      SchedulerBinding.instance.scheduleFrame();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      alive();
      item = readScreen().items.where((i) => i.nodeId == item.nodeId && i.scroll == null).firstOrNull ?? item;
    }
    highlight = (rect: item.rect, label: label);
    status = label;
    _changed();
    await Future<void>.delayed(highlightTime);
    alive();
    return item;
  }

  void _unhighlight() {
    highlight = null;
    status = '';
    _changed();
  }

  Future<Map<String, dynamic>> _navigate(String path, void Function() alive) async {
    if (!path.startsWith('/') || path.startsWith('//') || path.contains('\\') || RegExp(r'^/(logout|api)\b').hasMatch(path)) {
      throw ScreenControlException('Blocked unsafe or external path: $path');
    }
    if (!readScreen().inPane && _refs.isNotEmpty) _read(); // never closes a window the user opened
    status = path;
    _note('Open $path');
    _changed();
    await navigator.open(path);
    alive();
    await _settle(alive, min: const Duration(milliseconds: 450));
    _unhighlight();
    return _snapshot();
  }

  Future<Map<String, dynamic>> _click(String target, void Function() alive) async {
    var item = _find(target);
    if (isSignOutLabel(item.label)) throw const ScreenControlException('Blocked: the assistant cannot sign the user out.');
    if (item.tag == 'input' && item.type == 'range') throw const ScreenControlException('This is a slider. Use ui_type with a number.');
    item = await _show(item, 'Tap: ${item.label.isEmpty ? 'button without a name' : item.label}', alive);
    if (!await _agreed(item, alive)) return {'clicked': false, ..._skipped(item)};
    _note(item.scroll == null ? 'Tap ${item.label}' : item.label);
    await _acting(() async {
      _perform(item, item.scroll ?? SemanticsAction.tap);
      await _settle(alive, min: const Duration(milliseconds: 350), max: const Duration(seconds: 2));
    });
    _unhighlight();
    return {'clicked': true, 'target': item.label, 'snapshot': _snapshot()};
  }

  Map<String, dynamic> _skipped(ScreenItem item) => {'skipped': true, 'target': item.label, 'note': 'The user chose not to do this.'};

  /// Asks the user before a tap that may change something. Returns whether to go on.
  Future<bool> _agreed(ScreenItem item, void Function() alive) async {
    if (item.scroll != null || !(isApproveLabel(item.label) || (_confirmWrites && isWriteLabel(item.label)))) return true;
    confirming = item.label;
    final c = _confirmed = Completer<bool>();
    _changed();
    final yes = await c.future;
    alive();
    if (!yes) {
      _note('Skipped ${item.label}');
      _unhighlight();
      return false;
    }
    // The screen may have moved on while the user was deciding.
    final now = _read().items.where((i) => i.nodeId == item.nodeId && i.label == item.label).firstOrNull;
    if (now == null || now.disabled) {
      _unhighlight();
      throw const ScreenControlException('The screen changed before this was confirmed. Call ui_snapshot.');
    }
    return true;
  }

  Future<Map<String, dynamic>> _type(String target, String text, bool clear, void Function() alive) async {
    var item = _find(target);
    if (item.tag != 'input' || !const {'text', 'password', 'range'}.contains(item.type)) {
      throw ScreenControlException('"${item.label}" is not a text field.');
    }
    item = await _show(item, 'Type: ${item.label}', alive);
    if (item.type == 'range') {
      await _slide(item, text, alive);
    } else {
      final id = item.nodeId;
      SemanticsData? data() {
        SemanticsData? found;
        bool visit(SemanticsNode n) {
          if (n.id == id) found = n.getSemanticsData();
          if (found == null) n.visitChildren(visit);
          return found == null;
        }

        final root = RendererBinding.instance.renderViews.first.owner?.semanticsOwner?.rootSemanticsNode;
        if (root != null) visit(root);
        return found;
      }

      // A field only takes text while it has the focus.
      _perform(item, (data()?.hasAction(SemanticsAction.focus) ?? false) ? SemanticsAction.focus : SemanticsAction.tap);
      for (var i = 0; i < 20 && !(data()?.hasAction(SemanticsAction.setText) ?? false); i++) {
        SchedulerBinding.instance.scheduleFrame();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        alive();
      }
      final before = data();
      if (before == null || !before.hasAction(SemanticsAction.setText)) {
        _unhighlight();
        throw ScreenControlException('"${item.label}" did not accept typing.');
      }
      _perform(item, SemanticsAction.setText, clear ? text : '${before.value}$text');
    }
    _note('Type into ${item.label}${item.type == 'password' ? '' : ': ${_flat(text, 40)}'}');
    await _settle(alive, max: const Duration(milliseconds: 900));
    _unhighlight();
    return {'typed': true, 'target': item.label, if (item.type != 'password') 'value': text, 'snapshot': _snapshot()};
  }

  /// Steps a slider until it shows the wanted number, or as near as its steps get.
  Future<void> _slide(ScreenItem item, String text, void Function() alive) async {
    final want = double.tryParse(text.trim());
    double? shown() {
      final v = readScreen().items.where((i) => i.nodeId == item.nodeId && i.scroll == null).firstOrNull?.value;
      return double.tryParse(RegExp(r'-?\d+(\.\d+)?').firstMatch(v ?? '')?.group(0) ?? '');
    }

    var now = shown();
    if (want == null || now == null) throw const ScreenControlException('This slider needs a number.');
    final up = want > now;
    for (var i = 0; i < 200 && now != null && now != want && (want > now) == up; i++) {
      _perform(item, up ? SemanticsAction.increase : SemanticsAction.decrease);
      // Each step shows a moment later; stepping again too early would overshoot.
      var next = shown();
      for (var wait = 0; wait < 8 && next == now; wait++) {
        SchedulerBinding.instance.scheduleFrame();
        await Future<void>.delayed(const Duration(milliseconds: 40));
        alive();
        next = shown();
      }
      if (next == now) break;
      now = next;
    }
  }

  /// Opens a dropdown and picks from what appears, or picks one of the choices already showing.
  Future<Map<String, dynamic>> _select(String target, String value, void Function() alive) async {
    var item = _find(target);
    if (isSignOutLabel(item.label) || isSignOutLabel(value)) throw const ScreenControlException('Blocked: the assistant cannot sign the user out.');
    if (value.isEmpty) throw const ScreenControlException('Value is required.');
    final before = {for (final i in readScreen().items) i.nodeId};
    item = await _show(item, 'Choose: $value', alive);
    if (!await _agreed(item, alive)) return {'selected': null, ..._skipped(item)};
    await _acting(() async {
      _perform(item, SemanticsAction.tap);
      await _settle(alive, min: const Duration(milliseconds: 350), max: const Duration(seconds: 2));
    });
    final options = _read().items.where((i) => !before.contains(i.nodeId) && i.scroll == null && i.type != 'text' && !i.disabled).toList();
    String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();
    final want = norm(value);
    final pick = options.where((o) => norm(o.label) == want).firstOrNull ??
        (want.isEmpty ? null : options.where((o) => norm(o.label).contains(want)).firstOrNull);
    if (pick == null) {
      _unhighlight();
      throw ScreenControlException(options.isEmpty
          ? '"${item.label}" did not open a list of choices. Call ui_snapshot.'
          : 'Option "$value" not found. The list is open; choices: ${options.take(25).map((o) => o.label).join(', ')}. Click one of them.');
    }
    if (isSignOutLabel(pick.label)) throw const ScreenControlException('Blocked: the assistant cannot sign the user out.');
    final shown = await _show(pick, 'Choose: ${pick.label}', alive);
    if (!await _agreed(shown, alive)) return {'selected': null, ..._skipped(shown)};
    _note('Choose ${pick.label}');
    await _acting(() async {
      _perform(shown, SemanticsAction.tap);
      await _settle(alive, min: const Duration(milliseconds: 350), max: const Duration(seconds: 2));
    });
    _unhighlight();
    return {'selected': pick.label, 'snapshot': _snapshot()};
  }
}
