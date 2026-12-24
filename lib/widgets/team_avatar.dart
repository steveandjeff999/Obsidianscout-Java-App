import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/team_avatar_service.dart';
import '../theme/obsidian_tokens.dart';

/// Displays an official FRC team avatar (40x40 PNG from FIRST / TBA) when available,
/// collapsing gracefully to nothing if no avatar exists for the team.
class TeamAvatarBadge extends StatefulWidget {
  final ApiService apiService;
  final String eventKey;
  final int teamNumber;
  final double size;
  final double borderRadius;
  final EdgeInsetsGeometry padding;

  const TeamAvatarBadge({
    super.key,
    required this.apiService,
    required this.eventKey,
    required this.teamNumber,
    this.size = 20,
    this.borderRadius = 4,
    this.padding = EdgeInsets.zero,
  });

  @override
  State<TeamAvatarBadge> createState() => _TeamAvatarBadgeState();
}

class _TeamAvatarBadgeState extends State<TeamAvatarBadge> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _syncFromCacheOrFetch();
  }

  @override
  void didUpdateWidget(covariant TeamAvatarBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.eventKey != widget.eventKey ||
        oldWidget.teamNumber != widget.teamNumber) {
      _syncFromCacheOrFetch();
    }
  }

  Future<void> _syncFromCacheOrFetch() async {
    final cached = TeamAvatarService.instance
        .getCachedAvatarBytes(widget.eventKey, widget.teamNumber);
    if (cached != null) {
      if (mounted) setState(() => _bytes = cached);
      return;
    }
    if (widget.eventKey.trim().isEmpty) {
      if (mounted && _bytes != null) setState(() => _bytes = null);
      return;
    }
    await TeamAvatarService.instance
        .loadEventAvatars(widget.apiService, widget.eventKey);
    if (!mounted) return;
    final loaded = TeamAvatarService.instance
        .getCachedAvatarBytes(widget.eventKey, widget.teamNumber);
    if (loaded != _bytes) {
      setState(() => _bytes = loaded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null || bytes.isEmpty) return const SizedBox.shrink();
    final tokens = ObsidianTokens.of(context);
    return Container(
      width: widget.size,
      height: widget.size,
      padding: widget.padding,
      decoration: BoxDecoration(
        color: tokens.surface2,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        border: Border.all(color: tokens.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.memory(
        bytes,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}
