import 'package:flutter/material.dart';
import '../theme/obsidian_tokens.dart';
import '../theme/obsidian_ui_theme.dart';

class ObsidianGlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String subtitle;
  final bool isOnline;
  final List<Widget>? actions;

  const ObsidianGlassAppBar({
    super.key,
    required this.title,
    this.subtitle = "",
    this.isOnline = true,
    this.actions,
  });

  @override
  Size get preferredSize => const Size.fromHeight(80.0);

  @override
  Widget build(BuildContext context) {
    // Vintage poster style: the bar is the masthead, with the page title
    // hand-lettered and a heavy printed rule underneath.
    final poster = ObsidianTokens.isPoster;
    final bgColor = poster ? ObsidianTokens.posterMasthead : ObsidianUITheme.getSurfaceColor(context);
    final borderColor = poster ? ObsidianTokens.posterMastheadInk : ObsidianUITheme.getBorderColor(context);
    final titleColor = poster ? ObsidianTokens.posterMastheadTitle : ObsidianUITheme.getPrimaryTextColor(context);

    // Phones under ~420pt wide (iPhone 13/14/15 are 390pt) get a tighter bar so the title isn't squeezed.
    final narrow = MediaQuery.sizeOf(context).width < 420;

    // On the soda print's green masthead the status tag is printed in yellow.
    final statusColor = poster && ObsidianTokens.isPosterSoda
        ? ObsidianTokens.posterMastheadInk
        : isOnline
            ? ObsidianUITheme.successGreen
            : ObsidianUITheme.warningOrange;

    return Container(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 6.0,
        left: narrow ? 14.0 : 16.0,
        right: narrow ? 4.0 : 16.0,
        bottom: 10.0,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(
          bottom: BorderSide(
            color: borderColor,
            width: poster ? 3.0 : 1.0,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (subtitle.isNotEmpty)
                      Flexible(
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.2,
                            fontWeight: FontWeight.w500,
                            color: poster
                                ? ObsidianTokens.posterMastheadInk
                                : ObsidianUITheme.getSecondaryTextColor(context),
                          ),
                        ),
                      ),
                    if (subtitle.isNotEmpty) const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: statusColor.withValues(alpha: 0.35),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.circle,
                            size: 6,
                            color: statusColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isOnline ? 'ONLINE' : 'OFFLINE',
                            style: TextStyle(
                              fontSize: 9.0,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: poster
                      ? ObsidianTokens.posterDisplay(size: narrow ? 21.0 : 23.0, color: titleColor).copyWith(
                          height: 1.2,
                          shadows: [Shadow(color: ObsidianTokens.posterMastheadShadow, offset: const Offset(2, 2))],
                        )
                      : ObsidianTokens.serif(
                          base: TextStyle(color: titleColor, height: 1.15),
                          size: narrow ? 18.0 : 20.0,
                          weight: FontWeight.w600,
                        ),
                ),
              ],
            ),
          ),
          if (actions != null) ...[
            SizedBox(width: narrow ? 4 : 8),
            IconButtonTheme(
              data: IconButtonThemeData(
                style: IconButton.styleFrom(
                  visualDensity: narrow ? VisualDensity.compact : null,
                  padding: narrow ? const EdgeInsets.all(6) : null,
                  minimumSize: narrow ? const Size(40, 40) : null,
                ),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: actions!),
            ),
          ],
        ],
      ),
    );
  }
}
