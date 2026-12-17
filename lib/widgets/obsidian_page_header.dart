import 'package:flutter/material.dart';
import '../theme/obsidian_tokens.dart';

/// Plain page header matching the site: serif title, muted description, optional actions.
/// Mirrors `.main-content .card:has(h1)` in `design.css`.
class ObsidianPageHeader extends StatelessWidget {
  final String title;
  final String? description;
  final List<Widget> actions;
  final EdgeInsetsGeometry padding;

  const ObsidianPageHeader({
    super.key,
    required this.title,
    this.description,
    this.actions = const [],
    this.padding = const EdgeInsets.fromLTRB(0, 4, 0, 16),
  });

  @override
  Widget build(BuildContext context) {
    if (ObsidianTokens.isPoster) return _poster(context);
    final t = ObsidianTokens.of(context);
    final width = MediaQuery.sizeOf(context).width;
    // clamp(2rem, 2.6vw, 2.6rem) on the site, scaled down for phones
    final titleSize = (width * 0.026).clamp(26.0, 38.0);

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: ObsidianTokens.serif(
            base: TextStyle(color: t.ink, height: 1.08),
            size: titleSize,
            weight: FontWeight.w500,
          ),
        ),
        if (description != null && description!.isNotEmpty) ...[
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Text(
              description!,
              style: TextStyle(color: t.muted, fontSize: 15, height: 1.55),
            ),
          ),
        ],
      ],
    );

    if (actions.isEmpty) {
      return Padding(padding: padding, child: titleBlock);
    }

    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 600;
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                titleBlock,
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: actions),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: titleBlock),
              const SizedBox(width: 16),
              Flexible(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Poster style: compact 1950s/60s rounded marquee banner.
  Widget _poster(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final titleSize = (width * 0.026).clamp(22.0, 34.0);
    return Padding(
      padding: padding.add(const EdgeInsets.only(bottom: 4)),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: width < 600 ? 16 : 24, vertical: 16),
        decoration: BoxDecoration(
          color: ObsidianTokens.posterHeaderBg,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: ObsidianTokens.posterBorderInk, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x2E000000), offset: Offset(3, 4))],
        ),
        child: Column(
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: ObsidianTokens.serif(
                base: TextStyle(
                  color: ObsidianTokens.posterHeaderInk,
                  height: 1.12,
                  shadows: [Shadow(color: ObsidianTokens.posterHeaderShadow, offset: const Offset(2, 2))],
                ),
                size: titleSize,
                weight: FontWeight.w800,
              ),
            ),
            if (description != null && description!.isNotEmpty) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Text(
                  description!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: ObsidianTokens.fontSerif,
                    fontStyle: FontStyle.italic,
                    color: ObsidianTokens.posterHeaderMuted,
                    fontSize: 15.5,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: actions),
            ],
          ],
        ),
      ),
    );
  }
}
