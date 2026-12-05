import 'package:flutter/widgets.dart';
import '../l10n/app_localizations.dart';
import 'obsidian_tokens.dart';

/// Localized alliance name ("Red Alliance" / "Red"). When the user has
/// "Always Show Symbols & Patterns" on, it is prefixed with a letter cue
/// ("R · Red Alliance") so the alliance never relies on color alone.
String allianceLabel(BuildContext context, {required bool red, bool short = false}) {
  final name = short
      ? (red ? context.tr('common.red', 'Red') : context.tr('common.blue', 'Blue'))
      : (red
          ? context.tr('alliance_selection.red_alliance', 'Red Alliance')
          : context.tr('alliance_selection.blue_alliance', 'Blue Alliance'));
  if (!ObsidianTokens.showColorblindPatterns) return name;
  final cue = red ? context.tr('a11y.red_cue', 'R') : context.tr('a11y.blue_cue', 'B');
  return '$cue · $name';
}
