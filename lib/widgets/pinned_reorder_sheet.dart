import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/api_service.dart';

/// Reorder (and unpin) pinned pages (#17), opened from the Pinned group's reorder button in the menu. Drag the
/// handles, then Save; the order is shared with the website. [items] are the menu items of the pinned pages the user
/// can open (`pageId`, `labelKey`, `icon`); pins for pages they can't open keep their place at the end.
Future<void> showPinnedReorderSheet(BuildContext context, ApiService api, List<Map<String, dynamic>> items) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PinnedReorderSheet(api: api, items: items),
  );
}

class _PinnedReorderSheet extends StatefulWidget {
  final ApiService api;
  final List<Map<String, dynamic>> items;
  const _PinnedReorderSheet({required this.api, required this.items});

  @override
  State<_PinnedReorderSheet> createState() => _PinnedReorderSheetState();
}

class _PinnedReorderSheetState extends State<_PinnedReorderSheet> {
  late final List<Map<String, dynamic>> _items = List.of(widget.items);
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    final shown = _items.map((i) => i['pageId'] as String).toList();
    // Pins hidden from this user (no access now) stay stored, after the visible ones.
    final hidden = widget.api.pinnedPagesNotifier.value.where((p) => !widget.items.any((i) => i['pageId'] == p));
    final ok = await widget.api.setPinnedPages([...shown, ...hidden]);
    if (!mounted) return;
    Navigator.of(context).pop();
    if (!ok) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(context.tr('pins.save_failed', "Pinned on this device. It will reach your other devices once you're online.")),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(context.tr('pins.reorder_title', 'Reorder pinned pages'),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(context.tr('pins.reorder_hint', 'Drag to change the order. The order is the same on the website.')),
            ),
            Flexible(
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: _items.length,
                // newIndex already accounts for the removed item.
                onReorderItem: (from, to) => setState(() => _items.insert(to, _items.removeAt(from))),
                itemBuilder: (context, i) {
                  final item = _items[i];
                  return ListTile(
                    key: ValueKey(item['pageId']),
                    leading: Icon(item['icon'] as IconData?),
                    title: Text(context.tr(item['labelKey'] as String)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: context.tr('pins.unpin', 'Unpin from sidebar'),
                          icon: const Icon(Icons.push_pin_outlined),
                          onPressed: () => setState(() => _items.removeAt(i)),
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_handle_rounded),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('common.cancel', 'Cancel'))),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _saving ? null : _save, child: Text(context.tr('common.save', 'Save'))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
