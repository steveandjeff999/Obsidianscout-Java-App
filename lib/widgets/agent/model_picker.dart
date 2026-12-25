import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/assistant_engine.dart';
import '../../theme/obsidian_ui_theme.dart';
import '../ported_page_kit.dart';

String modelSize(int bytes) => bytes <= 0
    ? ''
    : bytes >= 1 << 30
        ? '${(bytes / (1 << 30)).toStringAsFixed(1)} GB'
        : '${(bytes / (1 << 20)).round()} MB';

enum ModelAction { use, remove }

/// Lets the user pick which model answers on this device. Resolves to what they chose, after they agreed to a download
/// or a deletion.
Future<(ModelAction, EngineModel)?> showModelPicker(BuildContext context, EngineModels models) async {
  final picked = await showModalBottomSheet<(ModelAction, EngineModel)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ObsidianUITheme.getSurfaceColor(context),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 0, 8, 16), children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(ctx.tr('agent.app.model.title', 'Model for this device'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          ),
          PortedNotice(ctx.tr('agent.app.model.notice',
              'On-device models are private: questions and data stay on this device. They only answer questions; drafting changes needs an API key.')),
          for (final m in models.models) _tile(ctx, m, selected: m.id == models.selected),
        ]),
      ),
    ),
  );
  if (picked == null || !context.mounted) return null;
  final (action, model) = picked;
  if (action == ModelAction.remove) {
    final ok = await confirmPortedAction(context,
        title: context.tr('agent.app.model.remove', 'Remove from this device'),
        message: context.trArgs('agent.app.model.remove_confirm', 'Delete {name} from this device? You can download it again later.', {'name': model.name}),
        confirmLabel: context.tr('common.delete', 'Delete'),
        destructive: true);
    return ok ? picked : null;
  }
  if (model.downloaded) return picked;
  final ok = await confirmPortedAction(context,
      title: context.trArgs('agent.app.model.download_title', 'Download {name}?', {'name': model.name}),
      message: context.trArgs('agent.app.model.download_confirm', 'This downloads {size} from your ObsidianScout server and keeps it on this device.',
          {'size': modelSize(model.downloadBytes)}),
      confirmLabel: context.tr('common.download', 'Download'));
  return ok ? picked : null;
}

Widget _tile(BuildContext context, EngineModel m, {required bool selected}) {
  final notes = [
    if (m.detail.isNotEmpty) m.detail,
    if (!m.external)
      m.downloaded ? context.tr('ai.settings.downloaded', 'On this device') : modelSize(m.downloadBytes),
    if (m.reason.isNotEmpty) m.reason,
  ].where((x) => x.isNotEmpty);
  return ListTile(
    enabled: m.usable,
    leading: Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
        color: selected ? ObsidianUITheme.getPrimaryAccent(context) : null),
    title: Text(m.name),
    subtitle: Text(notes.join(' · ')),
    trailing: m.external
        ? const Icon(Icons.cloud_outlined)
        : m.downloaded
            ? IconButton(
                tooltip: context.tr('agent.app.model.remove', 'Remove from this device'),
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => Navigator.of(context).pop((ModelAction.remove, m)))
            : m.usable
                ? const Icon(Icons.download_rounded)
                : null,
    onTap: () => Navigator.of(context).pop((ModelAction.use, m)),
  );
}

/// Shown above the chat box while a model downloads or loads.
class ModelProgressBar extends StatelessWidget {
  final EngineProgress progress;
  final VoidCallback onCancel;
  const ModelProgressBar({super.key, required this.progress, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final p = progress;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text([
              context.trArgs('agent.app.model.preparing', 'Getting {name} ready', {'name': p.name}),
              if (p.total > 0 && p.ratio < 1) '${modelSize(p.loaded)} / ${modelSize(p.total)}',
            ].join(' · '), style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 6),
            // Full means it is being loaded into memory, which gives no progress of its own.
            LinearProgressIndicator(value: p.ratio > 0 && p.ratio < 1 ? p.ratio : null),
          ]),
        ),
        IconButton(tooltip: context.tr('common.cancel', 'Cancel'), onPressed: onCancel, icon: const Icon(Icons.close_rounded)),
      ]),
    );
  }
}
