import 'dart:async';
import '../theme/obsidian_tokens.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_service.dart';
import '../theme/obsidian_ui_theme.dart';
import 'sanitized_banner_text.dart';
import '../services/net/adaptive_timer.dart';

class ObsidianBannerWidget extends StatefulWidget {
  final ApiService apiService;
  final bool isBarsVisible;
  final Duration refreshInterval;

  const ObsidianBannerWidget({
    super.key,
    required this.apiService,
    this.isBarsVisible = true,
    this.refreshInterval = const Duration(seconds: 10),
  });

  @override
  State<ObsidianBannerWidget> createState() => _ObsidianBannerWidgetState();
}

class _ObsidianBannerWidgetState extends State<ObsidianBannerWidget> {
  List<Map<String, dynamic>> _banners = [];
  /// Ids of closed announcements, saved on the device so they stay closed after a restart.
  static const String _dismissedKey = 'obsidianscout.dismissedBanners';
  static const int _maxDismissed = 200;
  final Set<String> _dismissedIds = {};
  bool _dismissedLoaded = false;
  final Set<String> _expandedIds = {};
  bool _isLoading = true;
  StreamSubscription<bool>? _onlineSub;
  Timer? _timer;
  bool _isFetching = false;

  @override
  void initState() {
    super.initState();
    _loadBanners();
    _timer = AdaptiveTimer(widget.refreshInterval, (_) {
      if (mounted && widget.apiService.isOnline) {
        _loadBanners();
      }
    });
    _onlineSub = widget.apiService.onOnlineStatusChanged.listen((_) {
      if (mounted) {
        _loadBanners();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _onlineSub?.cancel();
    super.dispose();
  }

  /// Built-in warnings reuse one id each time the problem happens, so closing one only lasts until the app restarts.
  static bool _isBuiltIn(String id) => id.startsWith('sys-') || id.startsWith('system-');

  Future<void> _loadDismissed() async {
    if (_dismissedLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _dismissedIds.addAll((prefs.getStringList(_dismissedKey) ?? const []).where((id) => !_isBuiltIn(id)));
      _dismissedLoaded = true;
    } catch (e) {
      debugPrint('[Banners] Could not load dismissed banners: $e');
    }
  }

  Future<void> _dismiss(String id) async {
    setState(() => _dismissedIds.add(id));
    if (id.isEmpty || _isBuiltIn(id)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = [...?prefs.getStringList(_dismissedKey)]
        ..remove(id)
        ..add(id);
      // Oldest first, so the list can't grow forever.
      if (saved.length > _maxDismissed) saved.removeRange(0, saved.length - _maxDismissed);
      await prefs.setStringList(_dismissedKey, saved);
    } catch (e) {
      debugPrint('[Banners] Could not save dismissed banner: $e');
    }
  }

  Future<void> _loadBanners() async {
    if (_isFetching) return;
    _isFetching = true;
    try {
      // Before the first banners show, so closed ones don't flash up on launch.
      await _loadDismissed();
      final banners = List<Map<String, dynamic>>.of(await widget.apiService.fetchBanners());

      // App/server API mismatch: a warning only, the app keeps working.
      final compatBanner = (await widget.apiService.checkServerCompatibility())?.toBanner();
      if (compatBanner != null) banners.insert(0, compatBanner);

      // Offline / local fallback check for missing eventKey or missing API key
      if (banners.isEmpty && !widget.apiService.isOnline) {
        final eventKey = await widget.apiService.fetchCurrentEventKey();
        if (eventKey == null || eventKey.isEmpty) {
          banners.add({
            'id': 'sys-no-event-key-offline',
            'message': 'No Event Key configured. Please set an Event Key in Settings.',
            'bannerType': 'warning',
            'isDismissible': true,
          });
        }
      }

      // Clean up expanded IDs for banners that no longer exist
      _expandedIds.retainWhere((id) => banners.any((b) => b['id']?.toString() == id));

      if (mounted) {
        bool isSame = false;
        if (_banners.length == banners.length) {
          isSame = true;
          for (int i = 0; i < banners.length; i++) {
            final a = banners[i];
            final b = _banners[i];
            if (a['id'] != b['id'] ||
                a['message'] != b['message'] ||
                a['bannerType'] != b['bannerType'] ||
                a['expandableMessage'] != b['expandableMessage'] ||
                a['isDismissible'] != b['isDismissible'] ||
                a['isExpandable'] != b['isExpandable']) {
              isSame = false;
              break;
            }
          }
        }

        if (!isSame || _isLoading) {
          setState(() {
            _banners = banners;
            _isLoading = false;
          });
        }
      }
    } catch (_) {
      if (mounted && _isLoading) {
        setState(() {
          _isLoading = false;
        });
      }
    } finally {
      _isFetching = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleBanners = _banners
        .where((b) => b['isDismissible'] != true || !_dismissedIds.contains(b['id']?.toString() ?? ''))
        .toList();

    if (_isLoading || visibleBanners.isEmpty) {
      return const SizedBox.shrink();
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: visibleBanners.map((banner) {
          final bannerType = (banner['bannerType'] ?? 'info').toString();
          final isDismissible = banner['isDismissible'] == true;
          final expandableMsg = banner['expandableMessage']?.toString().trim() ?? '';
          final isExpandable = banner['isExpandable'] == true && expandableMsg.isNotEmpty;
          final id = banner['id']?.toString() ?? '';
          final isExpanded = _expandedIds.contains(id);

          Color bannerColor;
          IconData bannerIcon;

          switch (bannerType) {
            case 'warning':
              bannerColor = ObsidianUITheme.warningOrange;
              bannerIcon = Icons.warning_amber_rounded;
              break;
            case 'danger':
            case 'error':
              bannerColor = ObsidianUITheme.errorRed;
              bannerIcon = Icons.error_outline_rounded;
              break;
            case 'success':
              bannerColor = ObsidianUITheme.successGreen;
              bannerIcon = Icons.check_circle_outline_rounded;
              break;
            case 'info':
            default:
              bannerColor = ObsidianUITheme.primaryAccent;
              bannerIcon = Icons.info_outline_rounded;
              break;
          }

          return Container(
            margin: const EdgeInsets.only(bottom: 8.0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ObsidianTokens.radius),
              color: bannerColor.withValues(alpha: 0.15),
              border: Border.all(color: bannerColor.withValues(alpha: 0.5), width: 1.2),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2.0),
                  child: Icon(bannerIcon, color: bannerColor, size: 22.0),
                ),
                const SizedBox(width: 12.0),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SanitizedBannerText(
                        text: banner['message']?.toString() ?? '',
                        linkColor: bannerColor,
                        style: TextStyle(
                          color: ObsidianUITheme.getPrimaryTextColor(context),
                          fontSize: 13.0,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (isExpandable) ...[
                        const SizedBox(height: 6.0),
                        InkWell(
                          onTap: () {
                            setState(() {
                              if (isExpanded) {
                                _expandedIds.remove(id);
                              } else {
                                _expandedIds.add(id);
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(4.0),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2.0),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  isExpanded ? 'Show Less' : 'Read More',
                                  style: TextStyle(
                                    color: bannerColor,
                                    fontSize: 12.0,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 2.0),
                                Icon(
                                  isExpanded
                                      ? Icons.keyboard_arrow_up_rounded
                                      : Icons.keyboard_arrow_down_rounded,
                                  color: bannerColor,
                                  size: 16.0,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (isExpanded)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.only(top: 6.0),
                            padding: const EdgeInsets.all(10.0),
                            decoration: BoxDecoration(
                              color: bannerColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                              border: Border.all(
                                color: bannerColor.withValues(alpha: 0.25),
                                width: 1.0,
                              ),
                            ),
                            child: SanitizedBannerText(
                              text: expandableMsg,
                              linkColor: bannerColor,
                              style: TextStyle(
                                color: ObsidianUITheme.getPrimaryTextColor(context),
                                fontSize: 12.0,
                                height: 1.4,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                if (isDismissible)
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: ObsidianUITheme.getSecondaryTextColor(context), size: 18.0),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => _dismiss(id),
                  ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}
