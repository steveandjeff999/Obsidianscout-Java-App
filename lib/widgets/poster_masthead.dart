import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../theme/obsidian_tokens.dart';
import 'obsidian_desktop_sidebar.dart';
import 'obsidian_nav_search.dart';
import 'obsidian_user_avatar.dart';

/// The vintage poster style's navigation on wide screens, in place of the
/// sidebar, as on the website: the brand hand-lettered at the top of the page,
/// the sections as a line of credits between printed rules, each opening a menu
/// of its pages, a page search at the end of that line, and the account as a
/// round price stamp in the corner.
class PosterMasthead extends StatefulWidget {
  final ApiService apiService;
  final int currentIndex;
  final bool isOnline;
  final ValueChanged<int> onSelectScreen;
  final VoidCallback? onOpenQrScanner;
  final VoidCallback? onLogout;
  final VoidCallback? onOpenAccounts;
  final ValueNotifier<int>? searchRequests;

  const PosterMasthead({
    super.key,
    required this.apiService,
    required this.currentIndex,
    required this.isOnline,
    required this.onSelectScreen,
    this.onOpenQrScanner,
    this.onLogout,
    this.onOpenAccounts,
    this.searchRequests,
  });

  @override
  State<PosterMasthead> createState() => _PosterMastheadState();
}

const _searchWidth = 210.0;

class _PosterMastheadState extends State<PosterMasthead> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  String _query = '';

  bool get _soda => ObsidianTokens.isPosterSoda;
  Color get _lineInk => ObsidianTokens.posterMastheadInk;
  ObsidianTokens get _tokens => ObsidianTokens.activePosterTokens;

  @override
  void initState() {
    super.initState();
    widget.searchRequests?.addListener(_focusSearch);
  }

  @override
  void didUpdateWidget(PosterMasthead oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.searchRequests != widget.searchRequests) {
      oldWidget.searchRequests?.removeListener(_focusSearch);
      widget.searchRequests?.addListener(_focusSearch);
    }
  }

  @override
  void dispose() {
    widget.searchRequests?.removeListener(_focusSearch);
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _focusSearch() {
    if (!mounted) return;
    _searchFocus.requestFocus();
    _search.selection = TextSelection(baseOffset: 0, extentOffset: _search.text.length);
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  void _open(Map<String, dynamic> item) {
    if (item['isAction'] == true) {
      (item['action'] as VoidCallback?)?.call();
    } else if (item['index'] is int) {
      widget.onSelectScreen(item['index'] as int);
    }
    if (_query.isNotEmpty) {
      _clearSearch();
      _searchFocus.unfocus();
    }
  }

  /// Sections with only the pages this user can open.
  List<Map<String, dynamic>> _sections() {
    return obsidianNavSections(onOpenQrScanner: widget.onOpenQrScanner)
        .map((s) => {
              'titleKey': s['titleKey'],
              'items': (s['items'] as List<Map<String, dynamic>>)
                  .where((i) => widget.apiService.hasPageAccess(i['pageId'] as String))
                  .toList(),
            })
        .where((s) => (s['items'] as List).isNotEmpty)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections();
    final searching = _query.trim().isNotEmpty;
    final matches = searching
        ? sections
            .expand((s) => s['items'] as List<Map<String, dynamic>>)
            .where((i) => navItemMatchesQuery(context, i, _query))
            .toList()
        : const <Map<String, dynamic>>[];

    return Container(
      color: ObsidianTokens.posterMasthead,
      padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 52,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(alignment: Alignment.centerLeft, child: _statusChip()),
                Align(alignment: Alignment.center, child: _brand()),
                Align(alignment: Alignment.centerRight, child: _accountStamp(context)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // The credits line, between a fine rule above and a double rule below.
          Container(height: 1.5, color: _lineInk),
          LayoutBuilder(builder: (context, c) {
            final centred = c.maxWidth >= 1180;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (centred) const SizedBox(width: _searchWidth),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: searching
                        ? _results(context, matches)
                        : _credits(context, sections, compact: c.maxWidth < 1100),
                  ),
                ),
                SizedBox(width: _searchWidth, child: _searchBox(context, matches)),
              ],
            );
          }),
          Container(height: 1.5, color: _lineInk),
          const SizedBox(height: 2.5),
          Container(height: 1.5, color: _lineInk),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _brand() {
    return Text(
      'ObsidianScout',
      style: ObsidianTokens.posterDisplay(size: 32, color: ObsidianTokens.posterMastheadTitle).copyWith(
        height: 1.05,
        shadows: [Shadow(color: ObsidianTokens.posterMastheadShadow, offset: const Offset(2.5, 2.5))],
      ),
    );
  }

  Widget _statusChip() {
    final online = widget.isOnline;
    final darkField = _soda || ObsidianTokens.isPosterDark;
    final fg = _soda
        ? ObsidianTokens.posterHighlight
        : (online ? _tokens.success : ObsidianTokens.posterAccentBtn);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: darkField ? Colors.transparent : _tokens.surface,
        border: Border.all(
          color: darkField ? _lineInk : ObsidianTokens.posterBorderInk,
          width: 1.3,
        ),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 7, color: fg),
          const SizedBox(width: 6),
          Text(
            online ? context.tr('status.online', 'Online') : context.tr('status.offline', 'Offline'),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }

  /// Small capitals drawn by hand (the serif has no small-caps feature): each
  /// word's first letter full size, the rest capitals at a smaller size.
  Widget _smallCaps(String text, double size, Color color) {
    final spans = <TextSpan>[];
    final words = text.split(' ');
    for (var w = 0; w < words.length; w++) {
      final word = words[w];
      if (word.isEmpty) continue;
      spans.add(TextSpan(text: word[0].toUpperCase(), style: TextStyle(fontSize: size)));
      if (word.length > 1) {
        spans.add(TextSpan(text: word.substring(1).toUpperCase(), style: TextStyle(fontSize: size * 0.76)));
      }
      if (w < words.length - 1) spans.add(const TextSpan(text: ' '));
    }
    return Text.rich(
      TextSpan(
        children: spans,
        style: TextStyle(
          fontFamily: ObsidianTokens.fontSerif,
          fontFamilyFallback: ObsidianTokens.serifFallback,
          fontWeight: FontWeight.w700,
          color: color,
          letterSpacing: 0.9,
          height: 1.2,
        ),
      ),
      maxLines: 1,
      softWrap: false,
    );
  }

  int? _activeSection(List<Map<String, dynamic>> sections) {
    for (var i = 0; i < sections.length; i++) {
      for (final item in sections[i]['items'] as List<Map<String, dynamic>>) {
        if (item['index'] == widget.currentIndex) return i;
      }
    }
    return null;
  }

  Widget _credits(BuildContext context, List<Map<String, dynamic>> sections, {required bool compact}) {
    final active = _activeSection(sections);
    final size = compact ? 14.5 : 17.0;
    final entries = <Widget>[];

    void separator() {
      if (entries.isEmpty) return;
      entries.add(Padding(
        padding: EdgeInsets.symmetric(horizontal: compact ? 2 : 5),
        child: Text('·', style: TextStyle(color: _lineInk, fontWeight: FontWeight.w700, fontSize: size)),
      ));
    }

    for (var i = 0; i < sections.length; i++) {
      final section = sections[i];
      final items = section['items'] as List<Map<String, dynamic>>;
      final titleKey = section['titleKey'] as String?;
      if (titleKey == null) {
        // The ungrouped pages (Dashboard, Event Info) are links on the line itself.
        for (final item in items) {
          separator();
          entries.add(_CreditButton(
            selected: item['index'] == widget.currentIndex,
            soda: _soda,
            onPressed: () => _open(item),
            child: _smallCaps(context.tr(item['labelKey'] as String), size, _creditColor(item['index'] == widget.currentIndex)),
          ));
        }
        continue;
      }
      separator();
      entries.add(_SectionMenu(
        items: items,
        selected: active == i,
        soda: _soda,
        currentIndex: widget.currentIndex,
        onOpen: _open,
        label: (selected) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _smallCaps(context.tr(titleKey), size, _creditColor(selected)),
            const SizedBox(width: 3),
            Text(
              '▾',
              style: TextStyle(
                fontSize: 11,
                color: _creditColor(selected).withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ));
    }

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 4,
      children: entries,
    );
  }

  Color _creditColor(bool selected) {
    if (_soda) return selected ? const Color(0xFF153C28) : ObsidianTokens.posterHighlight;
    if (ObsidianTokens.isPosterDark) return _tokens.ink;
    return selected ? _tokens.accent : _lineInk;
  }

  Widget _results(BuildContext context, List<Map<String, dynamic>> matches) {
    if (matches.isEmpty) {
      return Center(
        child: Text(
          context.tr('nav.search_empty', 'No pages match'),
          style: TextStyle(
            fontFamily: ObsidianTokens.fontSerif,
            fontStyle: FontStyle.italic,
            fontSize: 16,
            color: _lineInk,
          ),
        ),
      );
    }
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < matches.length; i++)
          ActionChip(
            onPressed: () => _open(matches[i]),
            backgroundColor: i == 0 ? ObsidianTokens.posterHighlight : _tokens.surface,
            side: BorderSide(color: ObsidianTokens.posterBorderInk, width: 1.2),
            shape: const StadiumBorder(),
            avatar: Icon(
              matches[i]['icon'] as IconData,
              size: 16,
              color: i == 0 ? ObsidianTokens.posterHighlightInk : _tokens.ink,
            ),
            label: Text(
              context.tr(matches[i]['labelKey'] as String),
              style: TextStyle(
                color: i == 0 ? ObsidianTokens.posterHighlightInk : _tokens.ink,
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
              ),
            ),
          ),
      ],
    );
  }

  Widget _searchBox(BuildContext context, List<Map<String, dynamic>> matches) {
    final borderInk = ObsidianTokens.posterBorderInk;
    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: SizedBox(
        height: 32,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): () {
              _clearSearch();
              _searchFocus.unfocus();
            },
          },
          child: TextField(
            controller: _search,
            focusNode: _searchFocus,
            onChanged: (v) => setState(() => _query = v),
            onSubmitted: (_) {
              if (matches.isNotEmpty) _open(matches.first);
            },
            style: TextStyle(fontSize: 13.5, color: _tokens.ink),
            cursorColor: _tokens.ink,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: ObsidianTokens.posterInputFill,
              hintText: context.tr('nav.search_pages', 'Search pages...'),
              hintStyle: TextStyle(fontSize: 13.5, color: _tokens.muted),
              prefixIcon: Icon(Icons.search_rounded, size: 17, color: _tokens.muted),
              prefixIconConstraints: const BoxConstraints(minWidth: 34),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(Icons.close_rounded, size: 16, color: _tokens.muted),
                      onPressed: _clearSearch,
                      tooltip: context.tr('common.clear', 'Clear'),
                    ),
              contentPadding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
              border: OutlineInputBorder(
                borderRadius: const BorderRadius.all(Radius.circular(999)),
                borderSide: BorderSide(color: borderInk, width: 1.5),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: const BorderRadius.all(Radius.circular(999)),
                borderSide: BorderSide(color: borderInk, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: const BorderRadius.all(Radius.circular(999)),
                borderSide: BorderSide(
                  color: _soda ? ObsidianTokens.posterHighlight : ObsidianTokens.posterAccentBtn,
                  width: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _accountStamp(BuildContext context) {
    final api = widget.apiService;
    final user = api.currentUser;
    final username = user?.username.isNotEmpty == true
        ? user!.username
        : (api.savedUsername.isNotEmpty ? api.savedUsername : 'Scout');
    final borderInk = ObsidianTokens.posterBorderInk;
    final menuText = TextStyle(color: _tokens.ink, fontSize: 14, fontWeight: FontWeight.w500);
    return MenuAnchor(
      alignmentOffset: const Offset(-150, 6),
      style: _menuStyle(),
      menuChildren: [
        MenuItemButton(
          leadingIcon: Icon(Icons.settings_rounded, size: 18, color: _tokens.ink),
          onPressed: () => widget.onSelectScreen(5),
          child: Text(context.tr('nav.settings', 'Settings'), style: menuText),
        ),
        if (widget.onOpenAccounts != null)
          MenuItemButton(
            leadingIcon: Icon(Icons.switch_account_rounded, size: 18, color: _tokens.ink),
            onPressed: widget.onOpenAccounts,
            child: Text(context.tr('accounts.switch', 'Switch account'), style: menuText),
          ),
        if (widget.onLogout != null)
          MenuItemButton(
            leadingIcon: Icon(Icons.logout_rounded, size: 18, color: ObsidianTokens.posterAccentBtn),
            onPressed: widget.onLogout,
            child: Text(
              context.tr('nav.logout', 'Log out'),
              style: menuText.copyWith(color: ObsidianTokens.posterAccentBtn),
            ),
          ),
      ],
      builder: (context, controller, _) => Tooltip(
        message: username,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => controller.isOpen ? controller.close() : controller.open(),
          child: Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _tokens.surface,
              border: Border.all(color: borderInk, width: 2),
            ),
            child: Container(
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: borderInk, width: 1)),
              padding: const EdgeInsets.all(1.5),
              child: ObsidianUserAvatar(
                profilePicture: user?.profilePicture,
                username: username,
                size: 32,
                serverUrl: api.currentServerUrl,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

MenuStyle _menuStyle() => MenuStyle(
      backgroundColor: WidgetStatePropertyAll(ObsidianTokens.activePosterTokens.surface),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(0),
      side: WidgetStatePropertyAll(BorderSide(color: ObsidianTokens.posterBorderInk, width: 1.5)),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
      ),
      padding: const WidgetStatePropertyAll(EdgeInsets.all(8)),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
    );

/// A plain link on the credits line.
class _CreditButton extends StatelessWidget {
  final bool selected;
  final bool soda;
  final VoidCallback onPressed;
  final Widget child;

  const _CreditButton({required this.selected, required this.soda, required this.onPressed, required this.child});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(999),
      hoverColor: ObsidianTokens.posterHighlight.withValues(alpha: 0.2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: selected
            ? (soda
                ? BoxDecoration(
                    color: ObsidianTokens.posterHighlight,
                    borderRadius: BorderRadius.circular(999),
                  )
                : BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: ObsidianTokens.posterAccentBtn, width: 3),
                    ),
                  ))
            : null,
        child: child,
      ),
    );
  }
}

/// A section on the credits line, opening a printed card with its pages laid
/// out in one to three columns.
class _SectionMenu extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  final bool selected;
  final bool soda;
  final int currentIndex;
  final ValueChanged<Map<String, dynamic>> onOpen;
  final Widget Function(bool selected) label;

  const _SectionMenu({
    required this.items,
    required this.selected,
    required this.soda,
    required this.currentIndex,
    required this.onOpen,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final columns = items.length >= 13 ? 3 : (items.length >= 6 ? 2 : 1);
    return MenuAnchor(
      style: _menuStyle(),
      alignmentOffset: const Offset(0, 6),
      menuChildren: [
        SizedBox(
          width: columns * 230.0,
          child: Wrap(
            children: [
              for (final item in items)
                SizedBox(
                  width: 230,
                  child: _MenuEntry(
                    item: item,
                    active: item['index'] == currentIndex,
                    onTap: () {
                      MenuController.maybeOf(context)?.close();
                      onOpen(item);
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
      builder: (context, controller, _) => _CreditButton(
        selected: selected || controller.isOpen,
        soda: soda,
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
        child: label(selected || controller.isOpen),
      ),
    );
  }
}

class _MenuEntry extends StatelessWidget {
  final Map<String, dynamic> item;
  final bool active;
  final VoidCallback onTap;

  const _MenuEntry({required this.item, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = ObsidianTokens.activePosterTokens;
    final fg = active ? ObsidianTokens.posterAccentBtnInk : tokens.ink;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: active ? ObsidianTokens.posterAccentBtn : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: () {
            final controller = MenuController.maybeOf(context);
            controller?.close();
            onTap();
          },
          hoverColor: ObsidianTokens.posterHighlight.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Icon(item['icon'] as IconData, size: 17, color: active ? fg : tokens.accent2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.tr(item['labelKey'] as String),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontSize: 14.5, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
