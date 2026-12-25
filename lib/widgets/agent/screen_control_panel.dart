import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/screen_control.dart';
import '../../shell/shell_screen_registry.dart' show MatchScoutParams, PitScoutParams, QualScoutParams;
import '../../theme/obsidian_tokens.dart';
import '../../theme/obsidian_ui_theme.dart';
import '../ported_page_kit.dart';

/// The page in the assistant's pane. Each visit starts it afresh, like loading a page on the website.
class AssistantPane extends ChangeNotifier {
  int index = 0;
  int visit = 0;
  MatchScoutParams? match;
  PitScoutParams? pit;
  QualScoutParams? qual;

  /// Shown instead of a page from the list, such as one team's details.
  WidgetBuilder? detail;

  void page(int index) => scout(index);

  void scout(int index, {MatchScoutParams? match, PitScoutParams? pit, QualScoutParams? qual, WidgetBuilder? detail}) {
    this
      ..index = index
      ..match = match
      ..pit = pit
      ..qual = qual
      ..detail = detail
      ..visit += 1;
    notifyListeners();
  }
}

/// A live page of the app inside the assistant, with what the assistant is doing and Stop above it. The page has its
/// own navigator, so whatever it opens stays in here too.
class ScreenControlPane extends StatefulWidget {
  final ScreenControl control;
  final AssistantPane pane;
  final String title;
  final Widget Function(int index, AssistantPane pane) buildPage;
  final VoidCallback onStop;
  const ScreenControlPane(
      {super.key, required this.control, required this.pane, required this.title, required this.buildPage, required this.onStop});

  @override
  State<ScreenControlPane> createState() => _ScreenControlPaneState();
}

class _ScreenControlPaneState extends State<ScreenControlPane> {
  bool _showLog = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.control;
    final muted = ObsidianUITheme.getSecondaryTextColor(context);
    final accent = ObsidianUITheme.getPrimaryAccent(context);
    return Container(
      margin: const EdgeInsets.all(8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor, border: Border.all(color: c.active ? accent : muted, width: 1.5), borderRadius: BorderRadius.circular(ObsidianTokens.radius)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: ObsidianUITheme.getSurfaceColor(context),
          padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 4, 2),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                Text(
                    c.status.isNotEmpty
                        ? c.status
                        : c.active
                            ? context.tr('agent.app.screen.title', 'The assistant is using this page')
                            : context.tr('agent.app.screen.ended', 'App control is off'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: muted)),
              ]),
            ),
            IconButton(
                tooltip: context.tr('agent.app.screen.log', 'Action log'),
                visualDensity: VisualDensity.compact,
                isSelected: _showLog,
                onPressed: () => setState(() => _showLog = !_showLog),
                icon: const Icon(Icons.list_alt_rounded, size: 20)),
            if (c.active) TextButton(onPressed: widget.onStop, child: Text(context.tr('ai.stop', 'Stop'))),
            IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                visualDensity: VisualDensity.compact,
                onPressed: c.dismiss,
                icon: const Icon(Icons.close_rounded, size: 20)),
          ]),
        ),
        if (_showLog)
          Container(
            constraints: const BoxConstraints(maxHeight: 120),
            color: ObsidianUITheme.getSurfaceColor(context),
            child: ListView(reverse: true, shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), children: [
              for (final line in c.log.reversed) Text(line, style: TextStyle(fontSize: 12, height: 1.5, color: muted)),
            ]),
          ),
        if (c.confirming != null) ScreenConfirm(control: c),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => MediaQuery(
              // Pages lay themselves out for the pane's size, not the window's.
              data: MediaQuery.of(context).copyWith(size: box.biggest, padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero, viewInsets: EdgeInsets.zero),
              child: Semantics(
                identifier: kAppPageSemantics,
                container: true,
                explicitChildNodes: true,
                child: ClipRect(
                  child: ListenableBuilder(
                    listenable: widget.pane,
                    builder: (context, _) => Navigator(
                      key: ValueKey(widget.pane.visit),
                      onGenerateRoute: (_) => MaterialPageRoute<void>(
                          builder: (context) => widget.pane.detail?.call(context) ?? widget.buildPage(widget.pane.index, widget.pane)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Asks before a tap that saves, sends, deletes or approves.
class ScreenConfirm extends StatelessWidget {
  final ScreenControl control;
  const ScreenConfirm({super.key, required this.control});

  @override
  Widget build(BuildContext context) {
    final label = control.confirming ?? '';
    return Container(
      color: ObsidianUITheme.getPrimaryAccent(context).withValues(alpha: 0.16),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(
            label.isEmpty
                ? context.tr('agent.app.screen.confirm_unnamed', 'Let it tap the highlighted button? It has no name.')
                : context.trArgs('agent.app.screen.confirm', 'Let it tap "{label}"?', {'label': label}),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        FilledButton(onPressed: () => control.answerConfirm(true), child: Text(context.tr('agent.app.screen.tap', 'Tap it'))),
        TextButton(onPressed: () => control.answerConfirm(false), child: Text(context.tr('agent.app.chat.skip', 'Skip'))),
      ]),
    );
  }
}

/// The permission card in the chat.
class ScreenPermissionCard extends StatefulWidget {
  final ScreenControl control;
  const ScreenPermissionCard({super.key, required this.control});
  @override
  State<ScreenPermissionCard> createState() => _ScreenPermissionCardState();
}

class _ScreenPermissionCardState extends State<ScreenPermissionCard> {
  bool _confirmWrites = true;

  @override
  Widget build(BuildContext context) {
    final p = widget.control.permission;
    if (p == null) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(context.tr('agent.app.screen.allow_title', 'Let the assistant use the app?'), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      Text(p.reason),
      const SizedBox(height: 4),
      Text(
          context.trArgs('agent.app.screen.allow_body',
              'It starts at {page}. It can read what is on screen, open pages, tap and type as you. What it reads is sent to your AI provider. You can stop it at any time.', {'page': p.path}),
          style: TextStyle(fontSize: 12.5, color: ObsidianUITheme.getSecondaryTextColor(context))),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        controlAffinity: ListTileControlAffinity.leading,
        value: _confirmWrites,
        onChanged: (v) => setState(() => _confirmWrites = v ?? true),
        title: Text(context.tr('agent.app.screen.confirm_writes', 'Ask me before it saves, sends or deletes')),
      ),
      Wrap(spacing: 8, children: [
        FilledButton(onPressed: () => widget.control.answerPermission(true, confirmWrites: _confirmWrites), child: Text(context.tr('agent.app.screen.allow', 'Allow'))),
        TextButton(onPressed: () => widget.control.answerPermission(false), child: Text(context.tr('agent.app.screen.deny', "Don't allow"))),
      ]),
    ]);
  }
}

/// Drawn over everything, dialogs included: the box around what is being used and, while a dialog hides the chat,
/// the confirmation, question and Stop. The assistant can't see or press anything in here.
class ScreenControlOverlay extends StatelessWidget {
  final ScreenControl control;
  final bool covered;
  final Widget? question;
  final VoidCallback onStop;
  const ScreenControlOverlay({super.key, required this.control, required this.covered, this.question, required this.onStop});

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Semantics(
      identifier: kScreenControlSemantics,
      container: true,
      explicitChildNodes: true,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(children: [
          if (control.highlight case final h?) _highlight(context, h.rect, h.label),
          if (covered && control.active)
            Positioned(
              left: 12,
              right: 12,
              bottom: 12 + media.viewInsets.bottom,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Material(
                    color: ObsidianUITheme.getSurfaceColor(context),
                    elevation: 12,
                    borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                    clipBehavior: Clip.antiAlias,
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
                        child: Row(children: [
                          Expanded(
                              child: Text(control.status.isNotEmpty ? control.status : context.tr('agent.app.screen.title', 'The assistant is using this page'),
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                          TextButton(onPressed: onStop, child: Text(context.tr('ai.stop', 'Stop'))),
                        ]),
                      ),
                      if (control.confirming != null) ScreenConfirm(control: control),
                      if (question != null) question!,
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _highlight(BuildContext context, Rect global, String label) {
    // The app may be drawn inside the system bars, so the window's coordinates are turned into this layer's.
    final box = Overlay.of(context).context.findRenderObject();
    final at = box is RenderBox && box.hasSize ? global.shift(-box.localToGlobal(Offset.zero)) : global;
    final accent = ObsidianUITheme.getPrimaryAccent(context);
    return Positioned.fromRect(
      rect: at.inflate(3),
      child: IgnorePointer(
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: DecoratedBox(
                decoration: BoxDecoration(color: accent.withValues(alpha: 0.14), border: Border.all(color: accent, width: 2), borderRadius: BorderRadius.circular(6))),
          ),
          PositionedDirectional(
            start: 0,
            top: at.top > 30 ? -26 : 4,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 260),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(color: ObsidianUITheme.getSurfaceColor(context), border: Border.all(color: accent), borderRadius: BorderRadius.circular(4)),
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ),
        ]),
      ),
    );
  }
}
