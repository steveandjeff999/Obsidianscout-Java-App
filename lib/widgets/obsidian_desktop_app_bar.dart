import 'package:flutter/material.dart';
import '../theme/obsidian_tokens.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';

class ObsidianDesktopAppBar extends StatefulWidget {
  final String title;
  final String subtitle;
  final bool isOnline;
  final ApiService apiService;
  final VoidCallback? onOpenQrScanner;
  final List<Widget>? actions;

  const ObsidianDesktopAppBar({
    super.key,
    required this.title,
    required this.subtitle,
    required this.isOnline,
    required this.apiService,
    this.onOpenQrScanner,
    this.actions,
  });

  @override
  State<ObsidianDesktopAppBar> createState() => _ObsidianDesktopAppBarState();
}

class _ObsidianDesktopAppBarState extends State<ObsidianDesktopAppBar> {
  @override
  void initState() {
    super.initState();
    widget.apiService.settingsNotifier.addListener(_onSettingsChanged);
  }

  @override
  void dispose() {
    widget.apiService.settingsNotifier.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ObsidianUITheme.isDark(context);
    // Vintage poster style: the bar is the masthead, printed on the paper (or
    // in yellow on the green field) with the brand hand-lettered.
    final poster = ObsidianTokens.isPoster;
    final bgColor = poster
        ? ObsidianTokens.posterMasthead
        : isDark
            ? ObsidianUITheme.getSurfaceColor(context).withValues(alpha: 0.85)
            : ObsidianUITheme.getSurfaceColor(context).withValues(alpha: 0.95);
    final borderColor = poster ? ObsidianTokens.posterMastheadInk : ObsidianUITheme.getBorderColor(context);
    final primaryTextColor = poster ? ObsidianTokens.posterMastheadInk : ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = poster ? ObsidianTokens.posterMastheadInk : ObsidianUITheme.getSecondaryTextColor(context);
    final primaryAccent = poster ? ObsidianTokens.posterMastheadInk : ObsidianUITheme.getPrimaryAccent(context);
    final eventKey = widget.apiService.currentSettings?.eventKey ?? '';

    return Container(
      width: double.infinity,
      height: poster ? 58.0 : 52.0,
      padding: const EdgeInsets.symmetric(horizontal: 20.0),
      decoration: BoxDecoration(
        color: bgColor,
        border: Border(bottom: BorderSide(color: borderColor, width: poster ? 3.0 : 1.0)),
      ),
      child: Row(
        children: [
          // Breadcrumb Title
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'ObsidianScout',
                    style: poster
                        ? ObsidianTokens.posterDisplay(size: 20.0, color: ObsidianTokens.posterMastheadTitle).copyWith(
                            shadows: [Shadow(color: ObsidianTokens.posterMastheadShadow, offset: const Offset(2, 2))],
                          )
                        : TextStyle(
                            fontSize: 13.0,
                            fontWeight: FontWeight.w500,
                            color: secondaryTextColor,
                          ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6.0),
                  child: Icon(Icons.chevron_right_rounded, size: 16.0, color: secondaryTextColor.withValues(alpha: 0.5)),
                ),
                Flexible(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontFamily: poster ? ObsidianTokens.fontSerif : null,
                      fontSize: poster ? 17.0 : 14.5,
                      fontWeight: FontWeight.bold,
                      color: primaryTextColor,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8.0),

          // Event Badge (if set)
          if (eventKey.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
              decoration: BoxDecoration(
                color: primaryAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6.0),
                border: Border.all(
                  color: primaryAccent.withValues(alpha: 0.35),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.event_available_rounded, size: 12.0, color: primaryAccent),
                  const SizedBox(width: 4.0),
                  Text(
                    eventKey.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11.0,
                      fontWeight: FontWeight.bold,
                      color: primaryAccent,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),

          const Spacer(),

          // Online / Offline Status Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
            margin: const EdgeInsets.only(right: 8.0),
            decoration: BoxDecoration(
              color: widget.isOnline ? ObsidianUITheme.successGreen.withValues(alpha: 0.12) : ObsidianUITheme.errorRed.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(ObsidianTokens.radius),
              border: Border.all(
                color: widget.isOnline ? ObsidianUITheme.successGreen.withValues(alpha: 0.3) : ObsidianUITheme.errorRed.withValues(alpha: 0.4),
                width: 0.8,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6.0,
                  height: 6.0,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.isOnline ? ObsidianUITheme.successGreen : ObsidianUITheme.errorRed,
                  ),
                ),
                const SizedBox(width: 6.0),
                Text(
                  widget.isOnline ? 'ONLINE' : 'OFFLINE',
                  style: TextStyle(
                    fontSize: 10.0,
                    fontWeight: FontWeight.bold,
                    color: widget.isOnline ? ObsidianUITheme.successGreen : ObsidianUITheme.errorRed,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),

          // Custom Actions
          if (widget.actions != null) ...widget.actions!,

          // QR Scanner Button
          if (widget.apiService.hasPageAccess('qr-scanner') && widget.onOpenQrScanner != null)
            IconButton(
              icon: Icon(
                Icons.qr_code_scanner_rounded,
                size: 19.0,
                color: poster ? ObsidianTokens.posterMastheadInk : ObsidianUITheme.defaultPrimaryAccent,
              ),
              tooltip: 'QR & Barcode Scanner',
              onPressed: widget.onOpenQrScanner,
              constraints: const BoxConstraints(minWidth: 34.0, minHeight: 34.0),
              padding: EdgeInsets.zero,
            ),

          // Theme Switcher Button (the poster styles are always printed on paper)
          if (!poster)
          ValueListenableBuilder<ObsidianThemeMode>(
            valueListenable: widget.apiService.obsidianThemeModeNotifier,
            builder: (ctx, mode, _) {
              final color = switch (mode) {
                ObsidianThemeMode.defaultTheme => ObsidianTokens.defaultDark.accent2,
                ObsidianThemeMode.dark => ObsidianUITheme.defaultPrimaryAccent,
                ObsidianThemeMode.light => ObsidianUITheme.warningOrange,
                ObsidianThemeMode.system => ObsidianUITheme.getPrimaryAccent(ctx),
              };
              return IconButton(
                icon: Icon(mode.icon, size: 19.0, color: color),
                tooltip: 'Theme: ${mode.displayLabel} — Switch to ${mode.nextToggleMode.displayLabel}',
                onPressed: widget.apiService.cycleThemeMode,
                constraints: const BoxConstraints(minWidth: 34.0, minHeight: 34.0),
                padding: EdgeInsets.zero,
              );
            },
          ),
        ],
      ),
    );
  }
}
