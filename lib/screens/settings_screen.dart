import '../models/agent_models.dart' show kAgentFeature;
import '../widgets/agent/ai_settings_card.dart';
import '../widgets/debug_config_card.dart';
import '../widgets/user_export_card.dart';
import 'season_rollover_screen.dart';
import '../widgets/event_readiness_card.dart';
import 'package:flutter/material.dart';
import '../widgets/obsidian_page_header.dart';
import '../theme/obsidian_tokens.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import '../services/app_update_service.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/watch_install_card.dart';
import '../services/auth_storage_service.dart';
import '../services/biometric_auth_service.dart';
import '../services/gamepad_service.dart';
import '../services/net/link_quality.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/adaptive_setting_row.dart';
import '../widgets/guest_links_card.dart';
import '../widgets/obsidian_glass_card.dart';
import '../widgets/terms_gate.dart';
import '../widgets/obsidian_user_avatar.dart';
import 'gamepad_settings_screen.dart';
import 'theme_editor_screen.dart';
import 'shared_api_keys_screen.dart';
import '../services/server_compat.dart';
import '../widgets/slack_integration_editor.dart';

class SettingsScreen extends StatefulWidget {
  final ApiService apiService;
  final VoidCallback onLogout;
  final VoidCallback? onNavigateConfigEditor;
  final VoidCallback? onNavigateUsers;
  final VoidCallback? onNavigateErrorReports;
  final VoidCallback? onNavigateLoadProfiler;
  final VoidCallback? onNavigateServerInsights;
  final VoidCallback? onNavigateRedisStatus;
  final VoidCallback? onNavigateThemeEditor;
  final bool isVisible;
  final bool isBarsVisible;

  const SettingsScreen({
    super.key,
    required this.apiService,
    required this.onLogout,
    this.onNavigateConfigEditor,
    this.onNavigateUsers,
    this.onNavigateErrorReports,
    this.onNavigateLoadProfiler,
    this.onNavigateServerInsights,
    this.onNavigateRedisStatus,
    this.onNavigateThemeEditor,
    this.isVisible = true,
    this.isBarsVisible = true,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// The connected server's API level, or null until known. Gates features older servers don't have.
  int? _serverApiLevel;

  bool get _isSuperAdmin => widget.apiService.currentUserRole.toUpperCase() == 'SUPERADMIN';

  /// Shared API keys are still being tested, so the editor only shows on servers that have them.
  bool get _showSharedApiKeys =>
      _isSuperAdmin && (_serverApiLevel ?? 0) >= kSharedApiKeysServerApiLevel;

  /// Reads the server's API level. Not limited to superadmins: the role may not be loaded yet when this screen is
  /// first built, and the check is one small cached request. [force] skips the 15-minute cache, so a server that
  /// was updated while the app stayed open is noticed as soon as Settings is opened again.
  Future<void> _loadServerApiLevel({bool force = false}) async {
    final compat = await widget.apiService.checkServerCompatibility(force: force);
    if (!mounted || compat == null) return;
    if (compat.serverApiLevel != _serverApiLevel) {
      setState(() => _serverApiLevel = compat.serverApiLevel);
    }
  }
  bool _isLoadingCache = true;
  bool _savingNonScoutingTools = false;
  bool _isSyncing = false;
  Map<String, int> _cacheSummary = {};

  List<Map<String, dynamic>> _sessions = [];
  bool _isLoadingSessions = false;
  bool _isRevokingSession = false;

  bool _isBiometricAvailable = false;
  bool _isBiometricEnrolled = false;
  bool _requirePasskeyOnLaunch = false;

  /// Only GitHub (non-store) release installs update themselves, so only they get the update card.
  bool _canSelfUpdate = false;
  bool _isCheckingForUpdate = false;
  /// Bumped when Settings is shown again, so the watch card looks for watches again.
  int _watchRefresh = 0;
  late final TextEditingController _customFontController;

  @override
  void initState() {
    super.initState();
    _customFontController = TextEditingController(text: widget.apiService.customFontName);
    _loadCacheSummary();
    _loadSessions();
    _loadBiometricSettings();
    _loadServerApiLevel();
    _loadUpdateAvailability();
  }

  @override
  void dispose() {
    _customFontController.dispose();
    super.dispose();
  }

  Future<void> _loadUpdateAvailability() async {
    final can = await AppUpdateService.instance.canSelfUpdate();
    if (mounted && can != _canSelfUpdate) setState(() => _canSelfUpdate = can);
  }

  Future<void> _checkForUpdateNow() async {
    if (_isCheckingForUpdate) return;
    setState(() => _isCheckingForUpdate = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final update = await AppUpdateService.instance.checkNow();
      if (!mounted) return;
      if (update != null) {
        await AppUpdateDialog.show(context, update);
      } else {
        messenger.showSnackBar(SnackBar(
          content: Text(context.tr('app_update.up_to_date',
                  'You have the latest version ({version}).')
              .replaceAll('{version}', AppUpdateService.installedVersion)),
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text(e is AppUpdateCheckException
            ? e.message
            : context.tr('app_update.check_failed', 'Could not check for updates.')),
        backgroundColor: ObsidianUITheme.errorRed,
        behavior: SnackBarBehavior.floating,
      ));
    } finally {
      if (mounted) setState(() => _isCheckingForUpdate = false);
    }
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      _watchRefresh++;
      _loadServerApiLevel(force: true);
      _loadCacheSummary();
      _loadSessions();
      _loadBiometricSettings();
    }
  }

  Future<void> _loadBiometricSettings() async {
    final available = await BiometricAuthService.isAvailable();
    if (!mounted) return;
    if (!available) {
      setState(() => _isBiometricAvailable = false);
      return;
    }
    final enrolled = await AuthStorageService.isEnrolled();
    final requireOnLaunch = await AuthStorageService.isRequireOnLaunch();
    if (mounted) {
      setState(() {
        _isBiometricAvailable = true;
        _isBiometricEnrolled = enrolled;
        _requirePasskeyOnLaunch = requireOnLaunch;
      });
    }
  }

  Future<String?> _showPasswordPromptDialog(String title, String message) {
    final controller = TextEditingController();
    final surfaceColor = ObsidianUITheme.getSurfaceColor(context);
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final tertiaryTextColor = ObsidianUITheme.getTertiaryTextColor(context);

    bool obscureText = true;
    bool isVerifying = false;
    String? errorMessage;

    return showDialog<String>(
      context: context,
      barrierDismissible: !isVerifying,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> submit() async {
            final text = controller.text;
            if (text.isEmpty) {
              setDialogState(() {
                errorMessage = 'Password cannot be empty.';
              });
              return;
            }

            setDialogState(() {
              isVerifying = true;
              errorMessage = null;
            });

            final isValid = await widget.apiService.verifyPassword(text);
            if (!isValid) {
              if (ctx.mounted) {
                setDialogState(() {
                  isVerifying = false;
                  errorMessage =
                      'Incorrect password. You must enter the exact password you used to sign in.';
                });
              }
              return;
            }

            if (ctx.mounted) {
              Navigator.of(ctx).pop(text);
            }
          }

          return AlertDialog(
            backgroundColor: surfaceColor,
            title: Text(title, style: TextStyle(color: primaryTextColor)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message,
                    style: TextStyle(color: secondaryTextColor, fontSize: 13)),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  obscureText: obscureText,
                  enabled: !isVerifying,
                  style: TextStyle(color: primaryTextColor),
                  onSubmitted: (_) => submit(),
                  decoration: InputDecoration(
                    labelText: 'Account Password',
                    labelStyle: TextStyle(color: ObsidianUITheme.primaryAccent),
                    errorText: errorMessage,
                    errorMaxLines: 3,
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscureText
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: secondaryTextColor,
                        size: 20,
                      ),
                      onPressed: () =>
                          setDialogState(() => obscureText = !obscureText),
                    ),
                    enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                            color: ObsidianUITheme.getBorderColor(context))),
                    focusedBorder: OutlineInputBorder(
                        borderSide:
                            BorderSide(color: ObsidianUITheme.primaryAccent)),
                    errorBorder: const OutlineInputBorder(
                        borderSide:
                            BorderSide(color: ObsidianUITheme.errorRed)),
                    focusedErrorBorder: const OutlineInputBorder(
                        borderSide:
                            BorderSide(color: ObsidianUITheme.errorRed)),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed:
                    isVerifying ? null : () => Navigator.of(ctx).pop(null),
                child: Text(context.tr('events.cancel'),
                    style: TextStyle(color: tertiaryTextColor)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: ObsidianUITheme.primaryAccent),
                onPressed: isVerifying ? null : submit,
                child: isVerifying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Confirm',
                        style: TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _handleToggleBiometric(bool enable) async {
    if (enable) {
      final password = await _showPasswordPromptDialog(
        'Enable Biometric Sign-In',
        'Please enter your password to securely store your credentials on this device.',
      );
      if (password == null || password.isEmpty) return;

      final authenticated = await BiometricAuthService.authenticate(
        reason: 'Verify your identity to enable biometric sign-in',
      );
      if (!authenticated) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Biometric authentication cancelled or failed.'),
              backgroundColor: ObsidianUITheme.warningOrange,
            ),
          );
        }
        return;
      }

      await widget.apiService.enrollBiometric(
        username: widget.apiService.savedUsername.isNotEmpty
            ? widget.apiService.savedUsername
            : (widget.apiService.currentUser?.username ?? ''),
        password: password,
        teamNumber: widget.apiService.currentUser?.teamNumber ?? 0,
        program: widget.apiService.currentUser?.program ?? 'FRC',
      );

      if (mounted) {
        setState(() => _isBiometricEnrolled = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Biometric sign-in enabled successfully!'),
            backgroundColor: ObsidianUITheme.successGreen,
            duration: Duration(seconds: 2),
          ),
        );
      }
    } else {
      final authenticated = await BiometricAuthService.authenticate(
        reason: 'Verify your identity to disable biometric sign-in',
      );
      if (!authenticated) return;

      await AuthStorageService.setEnrolled(false);
      if (mounted) {
        setState(() {
          _isBiometricEnrolled = false;
          _requirePasskeyOnLaunch = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Biometric sign-in disabled.'),
            backgroundColor: ObsidianUITheme.warningOrange,
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _handleToggleRequireOnLaunch(bool enable) async {
    final authenticated = await BiometricAuthService.authenticate(
      reason: enable
          ? 'Verify your identity to require passkey on app launch'
          : 'Verify your identity to disable launch requirement',
    );
    if (!authenticated) return;

    await AuthStorageService.setRequireOnLaunch(enable);
    if (mounted) {
      setState(() => _requirePasskeyOnLaunch = enable);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(enable
              ? 'Passkey is now required on launch.'
              : 'Passkey launch requirement disabled.'),
          backgroundColor: ObsidianUITheme.primaryAccent,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _loadCacheSummary() async {
    if (!mounted) return;
    setState(() => _isLoadingCache = true);
    final summary = await widget.apiService.getCacheSummary();
    if (mounted) {
      setState(() {
        _cacheSummary = summary;
        _isLoadingCache = false;
      });
    }
  }

  Future<void> _loadSessions() async {
    if (!widget.apiService.isLoggedIn || !mounted) return;
    setState(() => _isLoadingSessions = true);
    final sessions = await widget.apiService.fetchSessions();
    if (mounted) {
      setState(() {
        _sessions = sessions;
        _isLoadingSessions = false;
      });
    }
  }

  Future<void> _revokeSession(String sessionId, String deviceName) async {
    final surfaceColor = ObsidianUITheme.getSurfaceColor(context);
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final tertiaryTextColor = ObsidianUITheme.getTertiaryTextColor(context);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: surfaceColor,
        title:
            Text('Revoke Session', style: TextStyle(color: primaryTextColor)),
        content: Text(
          'Are you sure you want to revoke session for "$deviceName"? This device will be signed out immediately.',
          style: TextStyle(color: secondaryTextColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.tr('events.cancel'),
                style: TextStyle(color: tertiaryTextColor)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: ObsidianUITheme.errorRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Revoke', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isRevokingSession = true);
      final res = await widget.apiService.revokeSession(sessionId);
      if (mounted) {
        setState(() => _isRevokingSession = false);
        if (res.success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Session revoked successfully'),
              backgroundColor: ObsidianUITheme.primaryAccent,
              duration: Duration(seconds: 2),
            ),
          );
          _loadSessions();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res.message ?? 'Failed to revoke session'),
              backgroundColor: ObsidianUITheme.errorRed,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    }
  }

  Future<void> _revokeAllOtherSessions() async {
    final surfaceColor = ObsidianUITheme.getSurfaceColor(context);
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final tertiaryTextColor = ObsidianUITheme.getTertiaryTextColor(context);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: surfaceColor,
        title: Text('Revoke Other Sessions',
            style: TextStyle(color: primaryTextColor)),
        content: Text(
          'Are you sure you want to revoke all other active sessions? All other logged-in devices will be signed out immediately.',
          style: TextStyle(color: secondaryTextColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.tr('events.cancel'),
                style: TextStyle(color: tertiaryTextColor)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: ObsidianUITheme.errorRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Revoke All Others',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isRevokingSession = true);
      final res = await widget.apiService.revokeAllOtherSessions();
      if (mounted) {
        setState(() => _isRevokingSession = false);
        if (res.success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('All other sessions revoked successfully'),
              backgroundColor: ObsidianUITheme.primaryAccent,
              duration: Duration(seconds: 2),
            ),
          );
          _loadSessions();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res.message ?? 'Failed to revoke sessions'),
              backgroundColor: ObsidianUITheme.errorRed,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    }
  }

  IconData _getDeviceIcon(String clientType, String deviceName) {
    final name = deviceName.toLowerCase();
    if (name.contains('android') ||
        name.contains('iphone') ||
        name.contains('ios') ||
        clientType.toLowerCase() == 'mobile') {
      return Icons.smartphone_rounded;
    } else if (name.contains('ipad') || name.contains('tablet')) {
      return Icons.tablet_mac_rounded;
    } else if (name.contains('mac') ||
        name.contains('windows') ||
        name.contains('linux') ||
        name.contains('pc')) {
      return Icons.computer_rounded;
    }
    return Icons.devices_rounded;
  }

  String _formatSessionTime(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return 'Unknown';
    try {
      final dt = DateTime.tryParse(dateStr)?.toLocal();
      if (dt == null) return dateStr;
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inSeconds < 60) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      if (diff.inDays < 7) return '${diff.inDays}d ago';
      return '${dt.month}/${dt.day}/${dt.year}';
    } catch (_) {
      return dateStr;
    }
  }

  Future<void> _handleSyncNow() async {
    if (!mounted) return;
    setState(() => _isSyncing = true);
    await widget.apiService.recacheAll();
    if (!mounted) return;
    await _loadCacheSummary();
    if (!mounted) return;
    await _loadSessions();
    if (mounted) {
      setState(() => _isSyncing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('dashboard.sync_complete')),
          backgroundColor: ObsidianUITheme.primaryAccent,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _handleClearCache() async {
    final surfaceColor = ObsidianUITheme.getSurfaceColor(context);
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final tertiaryTextColor = ObsidianUITheme.getTertiaryTextColor(context);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: surfaceColor,
        title: Text(context.tr('settings.clear_cache'),
            style: TextStyle(color: primaryTextColor)),
        content: Text(
          'This will purge all locally saved teams, matches, configs, and analytics. New data will be fetched when online.',
          style: TextStyle(color: secondaryTextColor),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.tr('events.cancel'),
                style: TextStyle(color: tertiaryTextColor)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: ObsidianUITheme.errorRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(context.tr('graphs.clear_all'),
                style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await widget.apiService.clearAllCache();
      await _loadCacheSummary();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('All local cache cleared!'),
            backgroundColor: ObsidianUITheme.warningOrange,
            duration: Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _showEditServerUrlDialog() {
    final controller = TextEditingController(text: widget.apiService.serverUrl);
    final surfaceColor = ObsidianUITheme.getSurfaceColor(context);
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final tertiaryTextColor = ObsidianUITheme.getTertiaryTextColor(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: surfaceColor,
        title: Text(context.tr('login.server_url'),
            style: TextStyle(color: primaryTextColor)),
        content: TextField(
          controller: controller,
          style: TextStyle(color: primaryTextColor),
          decoration: InputDecoration(
            labelText: 'Server URL (e.g. http://192.168.1.50:8080)',
            labelStyle: TextStyle(color: ObsidianUITheme.primaryAccent),
            enabledBorder: OutlineInputBorder(
                borderSide:
                    BorderSide(color: ObsidianUITheme.getBorderColor(context))),
            focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(color: ObsidianUITheme.primaryAccent)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(context.tr('events.cancel'),
                style: TextStyle(color: tertiaryTextColor)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: ObsidianUITheme.primaryAccent),
            onPressed: () async {
              final newUrl = controller.text.trim();
              if (newUrl.isNotEmpty) {
                await widget.apiService.setServerUrl(newUrl);
                if (ctx.mounted) Navigator.of(ctx).pop();
                _handleSyncNow();
              }
            },
            child: Text(context.tr('settings.save'),
                style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  String _formatKeyName(String rawKey) {
    switch (rawKey) {
      case 'cache_config':
        return 'Match Scouting Config';
      case 'cache_pit_config':
        return 'Pit Scouting Config';
      case 'cache_qual_config':
        return 'Qual Scouting Config';
      case 'cache_settings':
        return 'App & Event Settings';
      case 'cache_scouting':
        return 'Scouting Submissions';
      case 'cache_pit_scouting':
        return 'Pit Scouting Submissions';
      case 'cache_qual_scouting':
        return 'Qual Scouting Submissions';
      case 'cache_prescout_scouting':
        return 'Prescout Match Submissions';
      case 'cache_prescout_pit_scouting':
        return 'Prescout Pit Submissions';
      case 'cache_prescout_qual_scouting':
        return 'Prescout Qual Submissions';
      case 'cache_analytics':
        return 'Analytics & Visualizations';
      default:
        if (rawKey.startsWith('cache_teams_'))
          return 'Teams List (${rawKey.replaceAll('cache_teams_', '')})';
        if (rawKey.startsWith('cache_matches_'))
          return 'Match Schedule (${rawKey.replaceAll('cache_matches_', '')})';
        // These keys end in the full URL: the path is the part that says what it is.
        final path = RegExp(r'https?://[^/]+(/[^?]*)').firstMatch(rawKey)?.group(1);
        if (rawKey.startsWith('cache_etag:')) return 'Server Response: ${path ?? rawKey}';
        if (rawKey.startsWith('cache_file:')) return 'Saved File: ${path ?? rawKey}';
        return rawKey.replaceAll('cache_', '').replaceAll('_', ' ');
    }
  }

  int get _totalBytes =>
      _cacheSummary.values.fold(0, (sum, size) => sum + size);

  Future<void> _setNonScoutingTools(bool enabled) async {
    setState(() => _savingNonScoutingTools = true);
    final result = await widget.apiService.setNonScoutingToolsEnabled(enabled);
    if (!mounted) return;
    setState(() => _savingNonScoutingTools = false);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (result.isSuccess) {
      messenger.showSnackBar(SnackBar(
        content: Text(enabled
            ? context.tr('settings.non_scouting_tools_enabled',
                'Non-scouting tools enabled')
            : context.tr('settings.non_scouting_tools_disabled',
                'Non-scouting tools disabled')),
        backgroundColor: ObsidianUITheme.primaryAccent,
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(result.message == 'offline'
            ? context.tr('settings.non_scouting_tools_offline',
                'Connect to the server to change this setting')
            : context.tr('settings.non_scouting_tools_failed',
                'Could not update the setting')),
        backgroundColor: ObsidianUITheme.errorRed,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final tertiaryTextColor = ObsidianUITheme.getTertiaryTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);

    return SingleChildScrollView(
      physics:
          const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: EdgeInsets.fromLTRB(
          16.0, 4.0, 16.0, widget.isBarsVisible ? 100.0 : 20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ObsidianPageHeader(
            title: context.tr('nav.settings_cache'),
            description: context.tr('subtitle.settings'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          ),

          // Team Theme & Styling Card
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.palette_rounded,
                            color: ObsidianUITheme.primaryAccent),
                        const SizedBox(width: 8),
                        Flexible(child: Text(
                          'Theme & Styling',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: primaryTextColor),
                        )),
                      ],
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            ObsidianUITheme.getPrimaryAccent(context),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill)),
                      ),
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Theme Editor',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () {
                        if (widget.onNavigateThemeEditor != null) {
                          widget.onNavigateThemeEditor!();
                        } else {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (ctx) => ThemeEditorScreen(
                                  apiService: widget.apiService),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                )),
                Divider(color: borderColor, height: 24),

                // Theme Mode (Light / Dark / System)
                AdaptiveSettingRow(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(context.tr('settings.theme_appearance', 'Theme Appearance'),
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: primaryTextColor)),
                              _helpTip(
                                context.tr('settings.theme_appearance_tip', 'Switch between dark mode, light mode, or follow your device system setting.'),
                                secondaryTextColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                              'Choose default (dark grey), dark, light, or follow device system theme.',
                              style: TextStyle(
                                  fontSize: 12, color: secondaryTextColor)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ValueListenableBuilder<ObsidianUiStyle>(
                      valueListenable: widget.apiService.uiStyleNotifier,
                      builder: (context, uiStyle, _) {
                        return ValueListenableBuilder<ObsidianThemeMode>(
                          valueListenable:
                              widget.apiService.obsidianThemeModeNotifier,
                          builder: (context, currentMode, _) {
                            final frosted = uiStyle.isFrosted;
                            final poster = uiStyle.isPoster;
                            final effectiveValue = frosted
                                ? (currentMode == ObsidianThemeMode.light
                                    ? ObsidianThemeMode.light
                                    : ObsidianThemeMode.dark)
                                : currentMode;
                            return DropdownButton<ObsidianThemeMode>(
                              isExpanded: true,
                              value: effectiveValue,
                              dropdownColor:
                                  ObsidianUITheme.getSurfaceColor(context),
                              style: TextStyle(
                                  color: primaryTextColor,
                                  fontWeight: FontWeight.bold),
                              underline: Container(
                                  height: 2,
                                  color:
                                      ObsidianUITheme.getPrimaryAccent(context)),
                              items: frosted
                                  ? const [
                                      DropdownMenuItem(
                                          value: ObsidianThemeMode.dark,
                                          child: Text('Dark Mode')),
                                      DropdownMenuItem(
                                          value: ObsidianThemeMode.light,
                                          child: Text('Light Mode')),
                                    ]
                                  : const [
                                      DropdownMenuItem(
                                          value: ObsidianThemeMode.defaultTheme,
                                          child: Text(
                                              'Default (Old)')),
                                      DropdownMenuItem(
                                          value: ObsidianThemeMode.dark,
                                          child: Text('Dark Mode')),
                                      DropdownMenuItem(
                                          value: ObsidianThemeMode.light,
                                          child: Text('Light Mode')),
                                      DropdownMenuItem(
                                          value: ObsidianThemeMode.system,
                                          child: Text('System Default')),
                                    ],
                              // The poster styles are always printed on paper.
                              onChanged: poster
                                  ? null
                                  : (newMode) async {
                                      if (newMode != null) {
                                        await widget.apiService
                                            .setObsidianThemeMode(newMode);
                                      }
                                    },
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),

                // Interface Style (standard or a vintage poster print), as on the website
                AdaptiveSettingRow(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.tr('config.ui_style', 'Interface Style'),
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: primaryTextColor)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ValueListenableBuilder<ObsidianUiStyle>(
                      valueListenable: widget.apiService.uiStyleNotifier,
                      builder: (context, current, _) {
                        return DropdownButton<ObsidianUiStyle>(
                          isExpanded: true,
                          value: current,
                          dropdownColor:
                              ObsidianUITheme.getSurfaceColor(context),
                          style: TextStyle(
                              color: primaryTextColor,
                              fontWeight: FontWeight.bold),
                          underline: Container(
                              height: 2,
                              color: ObsidianUITheme.getPrimaryAccent(context)),
                          items: [
                            DropdownMenuItem(
                                value: ObsidianUiStyle.frosted,
                                child: Text(context.tr(
                                    'config.ui_style_frosted',
                                    'Default'))),
                            DropdownMenuItem(
                                value: ObsidianUiStyle.standard,
                                child: Text(context.tr(
                                    'config.ui_style_standard',
                                    'Default (Old)'))),
                            DropdownMenuItem(
                                value: ObsidianUiStyle.posterSheet,
                                child: Text(context.tr('config.ui_style_poster_sheet', 'Poster (Cream)'))),
                            // Retired styles: listed only while in use, since the
                            // dropdown needs an item for its current value.
                            if (current == ObsidianUiStyle.posterSoda)
                              DropdownMenuItem(
                                value: ObsidianUiStyle.posterSoda,
                                child: Text(context.tr('config.ui_style_poster_soda', 'Poster (Green)'))),
                            if (current == ObsidianUiStyle.posterDiner)
                              DropdownMenuItem(
                                value: ObsidianUiStyle.posterDiner,
                                child: Text(context.tr('config.ui_style_poster_diner', 'Poster (Teal)'))),
                            if (current == ObsidianUiStyle.posterBlueprint)
                              DropdownMenuItem(
                                value: ObsidianUiStyle.posterBlueprint,
                                child: Text(context.tr('config.ui_style_poster_blueprint', 'Poster (Blue)'))),
                            DropdownMenuItem(
                                value: ObsidianUiStyle.posterJazz,
                                child: Text(context.tr('config.ui_style_poster_jazz', 'Poster (Dark)'))),
                          ],
                          onChanged: (style) async {
                            if (style != null) {
                              await widget.apiService.setUiStyle(style);
                            }
                          },
                        );
                      },
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),

                // Enable Page Colors Toggle (Frosted Monochrome option)
                ValueListenableBuilder<bool>(
                  valueListenable: widget.apiService.pageColorsEnabledNotifier,
                  builder: (context, pageColorsEnabled, _) {
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                        context.tr('config.page_colors',
                                            'Enable Page Colors'),
                                        style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: primaryTextColor)),
                                  ),
                                  _helpTip(
                                    context.tr('config.page_colors_tip',
                                        'Show red/blue alliance and status colors in the Default style. Turn off for pure black & white.'),
                                    secondaryTextColor,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Keep alliance and status colors visible in the Default style.',
                                style: TextStyle(
                                    fontSize: 12, color: secondaryTextColor),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Switch(
                          value: pageColorsEnabled,
                          activeTrackColor:
                              ObsidianUITheme.getPrimaryAccent(context),
                          activeThumbColor: ObsidianUITheme.contrastOn(
                              ObsidianUITheme.getPrimaryAccent(context)),
                          onChanged: (val) async {
                            await widget.apiService.setPageColorsEnabled(val);
                          },
                        ),
                      ],
                    );
                  },
                ),
                Divider(color: borderColor, height: 24),

                // Next Match Reminder Toast Toggle
                ValueListenableBuilder<bool>(
                  valueListenable:
                      widget.apiService.nextMatchToastEnabledNotifier,
                  builder: (context, toastEnabled, _) {
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                        context.tr('config.next_match_toast',
                                            'Next Match Reminder Toast'),
                                        style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: primaryTextColor)),
                                  ),
                                  _helpTip(
                                    context.tr('config.next_match_toast_tip',
                                        'Shows a floating reminder with your next assigned match and a quick link to scout it. Hidden on scouting forms.'),
                                    secondaryTextColor,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Show a floating pill for your next assigned match outside scouting forms.',
                                style: TextStyle(
                                    fontSize: 12, color: secondaryTextColor),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Switch(
                          value: toastEnabled,
                          activeTrackColor:
                              ObsidianUITheme.getPrimaryAccent(context),
                          activeThumbColor: ObsidianUITheme.contrastOn(
                              ObsidianUITheme.getPrimaryAccent(context)),
                          onChanged: (val) async {
                            await widget.apiService
                                .setNextMatchToastEnabled(val);
                          },
                        ),
                      ],
                    );
                  },
                ),
                Divider(color: borderColor, height: 24),

                // Apply Website Custom Theme Toggle
                ValueListenableBuilder<bool>(
                  valueListenable:
                      widget.apiService.useServerCustomThemeNotifier,
                  builder: (context, useServerTheme, _) {
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(context.tr('settings.use_custom_theme', 'Apply Website Custom Theme'),
                                        style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: primaryTextColor)),
                                  ),
                                  _helpTip(
                                    context.tr('settings.use_custom_theme_tip', 'Syncs custom colors, gradients, and button shapes configured by your team on the website.'),
                                    secondaryTextColor,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Synchronize visual branding, accent colors, gradients, and button shapes configured on the team website.',
                                style: TextStyle(
                                    fontSize: 12, color: secondaryTextColor),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Switch(
                          value: useServerTheme,
                          activeTrackColor:
                              ObsidianUITheme.getPrimaryAccent(context),
                          activeThumbColor: Colors.white,
                          onChanged: (val) async {
                            await widget.apiService
                                .setUseServerCustomTheme(val);
                          },
                        ),
                      ],
                    );
                  },
                ),
                Divider(color: borderColor, height: 24),

                // Font Family Selection
                ValueListenableBuilder<String>(
                  valueListenable: widget.apiService.fontPresetNotifier,
                  builder: (context, currentFontPreset, _) {
                    const presets = <String, String>{
                      'default': 'Default (Site Type)',
                      'ibm-plex-sans-devanagari': 'IBM Plex Sans Devanagari',
                      'ibm-plex-sans': 'IBM Plex Sans',
                      'roboto': 'Roboto',
                      'system': 'System Default',
                      'newsreader': 'Newsreader (Serif)',
                      'ibm-plex-mono': 'IBM Plex Mono',
                      'custom': 'Custom Font...',
                    };
                    final safePreset = presets.containsKey(currentFontPreset)
                        ? currentFontPreset
                        : 'default';
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AdaptiveSettingRow(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(context.tr('settings.app_font', 'App Font'),
                                          style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: primaryTextColor)),
                                      _helpTip(
                                        context.tr('settings.app_font_tip', 'Choose a built-in typeface or enter any font family installed on this device.'),
                                        secondaryTextColor,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Choose a built-in font or enter a custom font installed on your device.',
                                    style: TextStyle(
                                        fontSize: 12, color: secondaryTextColor),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            DropdownButton<String>(
                              isExpanded: true,
                              value: safePreset,
                              dropdownColor:
                                  ObsidianUITheme.getSurfaceColor(context),
                              style: TextStyle(
                                  color: primaryTextColor,
                                  fontWeight: FontWeight.bold),
                              underline: Container(
                                  height: 2,
                                  color:
                                      ObsidianUITheme.getPrimaryAccent(context)),
                              items: presets.entries
                                  .map((e) => DropdownMenuItem<String>(
                                        value: e.key,
                                        child: Text(e.value),
                                      ))
                                  .toList(),
                              onChanged: (val) async {
                                if (val != null) {
                                  await widget.apiService.setFontPreset(val);
                                }
                              },
                            ),
                          ],
                        ),
                        if (safePreset == 'custom') ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _customFontController,
                                  style: TextStyle(
                                      color: primaryTextColor, fontSize: 14),
                                  decoration: InputDecoration(
                                    labelText: 'Custom Font Family Name',
                                    hintText: 'e.g. Curlz MT, Segoe UI, Arial',
                                    labelStyle: TextStyle(
                                        color: secondaryTextColor, fontSize: 13),
                                    hintStyle: TextStyle(
                                        color: tertiaryTextColor, fontSize: 13),
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 10),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                          ObsidianTokens.radiusSm),
                                      borderSide:
                                          BorderSide(color: borderColor),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                          ObsidianTokens.radiusSm),
                                      borderSide:
                                          BorderSide(color: borderColor),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(
                                          ObsidianTokens.radiusSm),
                                      borderSide: BorderSide(
                                          color: ObsidianUITheme.getPrimaryAccent(
                                              context)),
                                    ),
                                  ),
                                  onChanged: (val) async {
                                    await widget.apiService
                                        .setCustomFontName(val);
                                  },
                                  onSubmitted: (val) async {
                                    await widget.apiService
                                        .setCustomFontName(val);
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor:
                                      ObsidianUITheme.getPrimaryAccent(context),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 11),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                          ObsidianTokens.radiusSm)),
                                ),
                                onPressed: () async {
                                  await widget.apiService
                                      .setCustomFontName(_customFontController.text);
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Custom font applied'),
                                      behavior: SnackBarBehavior.floating,
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                },
                                child: const Text('Apply'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ValueListenableBuilder<String>(
                            valueListenable:
                                widget.apiService.customFontNameNotifier,
                            builder: (context, customName, _) {
                              return Text(
                                'Preview: The quick brown fox jumps over the lazy dog (1234)',
                                style: TextStyle(
                                  fontFamily: ObsidianTokens.activeSansFont,
                                  fontFamilyFallback:
                                      ObsidianTokens.activeSansFallback,
                                  fontSize: 13,
                                  color: secondaryTextColor,
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    );
                  },
                ),

                if (widget.apiService.isAdmin &&
                    widget.onNavigateThemeEditor != null) ...[
                  Divider(color: borderColor, height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor:
                            ObsidianUITheme.getPrimaryAccent(context),
                        side: BorderSide(
                            color: ObsidianUITheme.getPrimaryAccent(context)
                                .withValues(alpha: 0.5)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(ObsidianTokens.radius)),
                        padding: const EdgeInsets.symmetric(
                            vertical: 12, horizontal: 16),
                      ),
                      icon: const Icon(Icons.palette_outlined, size: 20),
                      label: const Text('Open Team Theme Customizer',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      onPressed: widget.onNavigateThemeEditor,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Accessibility & Color Vision Card
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.accessibility_new_rounded,
                        color: ObsidianUITheme.getPrimaryAccent(context),
                        size: 20),
                    const SizedBox(width: 8),
                    Flexible(child: Text(
                      context.tr('settings.cb_title', 'Color Vision & Accessibility'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: primaryTextColor,
                      ),
                    )),
                  ],
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<String>(
                  valueListenable: widget.apiService.colorVisionProfileNotifier,
                  builder: (context, currentProfile, _) {
                    final profiles = <String, String>{
                      'off': context.tr('settings.cb_profile_off', 'Standard (Off)'),
                      'protanopia': context.tr('settings.cb_profile_protanopia', 'Protanopia (Red-Weak)'),
                      'deuteranopia': context.tr('settings.cb_profile_deuteranopia', 'Deuteranopia (Green-Weak)'),
                      'tritanopia': context.tr('settings.cb_profile_tritanopia', 'Tritanopia (Blue-Yellow)'),
                      'high_contrast': context.tr('settings.cb_profile_high_contrast', 'High Contrast'),
                    };
                    final safeValue = profiles.containsKey(currentProfile)
                        ? currentProfile
                        : 'off';
                    return AdaptiveSettingRow(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      context.tr('settings.cb_profile', 'Color Vision Profile'),
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: primaryTextColor),
                                    ),
                                  ),
                                  _helpTip(
                                    context.tr('settings.cb_profile_tip', 'Adapts status colors (success/warning/danger) and chart palettes for this device.'),
                                    secondaryTextColor,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.tr('settings.cb_profile_desc', 'Adapts status colors (success/warning/danger) and chart palettes for this device.'),
                                style: TextStyle(
                                    fontSize: 12, color: secondaryTextColor),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        DropdownButton<String>(
                          isExpanded: true,
                          value: safeValue,
                          dropdownColor:
                              ObsidianUITheme.getSurfaceColor(context),
                          style: TextStyle(
                              color: primaryTextColor,
                              fontSize: 13,
                              fontWeight: FontWeight.bold),
                          underline: Container(
                            height: 1,
                            color: ObsidianUITheme.getPrimaryAccent(context),
                          ),
                          items: profiles.entries
                              .map((e) => DropdownMenuItem<String>(
                                    value: e.key,
                                    child: Text(e.value),
                                  ))
                              .toList(),
                          onChanged: (val) async {
                            if (val == null) return;
                            await widget.apiService.setColorVisionProfile(val);
                          },
                        ),
                      ],
                    );
                  },
                ),
                Divider(color: borderColor, height: 24),
                ValueListenableBuilder<bool>(
                  valueListenable:
                      widget.apiService.safeAllianceColorsNotifier,
                  builder: (context, safeAlliances, _) {
                    return SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              context.tr('settings.cb_safe_alliances', 'Colorblind-Safe Alliance Colors'),
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: primaryTextColor),
                            ),
                          ),
                          _helpTip(
                            context.tr('settings.cb_safe_alliances_tip', 'Uses high-contrast Orange & Blue instead of Red & Blue for alliance badges and predictions.'),
                            secondaryTextColor,
                          ),
                        ],
                      ),
                      subtitle: Text(
                        context.tr('settings.cb_safe_alliances_desc', 'Uses high-contrast Orange & Blue instead of Red & Blue for alliance badges.'),
                        style: TextStyle(
                            fontSize: 12, color: secondaryTextColor),
                      ),
                      value: safeAlliances,
                      activeThumbColor:
                          ObsidianUITheme.getPrimaryAccent(context),
                      onChanged: (val) =>
                          widget.apiService.setSafeAllianceColors(val),
                    );
                  },
                ),
                Divider(color: borderColor, height: 24),
                ValueListenableBuilder<bool>(
                  valueListenable:
                      widget.apiService.showColorblindPatternsNotifier,
                  builder: (context, showPatterns, _) {
                    return SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              context.tr('settings.cb_patterns', 'Always Show Symbols & Patterns'),
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: primaryTextColor),
                            ),
                          ),
                          _helpTip(
                            context.tr('settings.cb_patterns_tip', 'Adds R/B labels, status icons, and distinct line/marker styles so meaning never relies on color alone.'),
                            secondaryTextColor,
                          ),
                        ],
                      ),
                      subtitle: Text(
                        context.tr('settings.cb_patterns_desc', 'Adds R/B labels, status icons, and distinct line/marker styles to charts.'),
                        style: TextStyle(
                            fontSize: 12, color: secondaryTextColor),
                      ),
                      value: showPatterns,
                      activeThumbColor:
                          ObsidianUITheme.getPrimaryAccent(context),
                      onChanged: (val) =>
                          widget.apiService.setShowColorblindPatterns(val),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Builder(
                  builder: (context) {
                    final tokens = ObsidianTokens.of(context);
                    final showPatterns = ObsidianTokens.showColorblindPatterns;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _a11yPreviewChip(
                          label: showPatterns
                              ? '${context.tr('a11y.red_cue', 'R')} · ${context.tr('settings.cb_preview_red', 'Red')}'
                              : context.tr('settings.cb_preview_red', 'Red'),
                          color: tokens.allianceRed,
                          surface: tokens.allianceRedSurface,
                          icon: showPatterns ? Icons.square_rounded : null,
                        ),
                        _a11yPreviewChip(
                          label: showPatterns
                              ? '${context.tr('a11y.blue_cue', 'B')} · ${context.tr('settings.cb_preview_blue', 'Blue')}'
                              : context.tr('settings.cb_preview_blue', 'Blue'),
                          color: tokens.allianceBlue,
                          surface: tokens.allianceBlueSurface,
                          icon: showPatterns ? Icons.circle : null,
                        ),
                        _a11yPreviewChip(
                          label: context.tr('settings.cb_preview_ok', 'OK'),
                          color: tokens.success,
                          surface: tokens.success.withValues(alpha: 0.14),
                          icon: showPatterns ? Icons.check_circle_outline : null,
                        ),
                        _a11yPreviewChip(
                          label: context.tr('settings.cb_preview_warn', 'Warn'),
                          color: tokens.warning,
                          surface: tokens.warning.withValues(alpha: 0.14),
                          icon: showPatterns ? Icons.warning_amber_rounded : null,
                        ),
                        _a11yPreviewChip(
                          label: context.tr('settings.cb_preview_alert', 'Alert'),
                          color: tokens.danger,
                          surface: tokens.danger.withValues(alpha: 0.14),
                          icon: showPatterns ? Icons.error_outline : null,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Export my data (#87): made in the background; a notification says when it is ready.
          UserExportCard(apiService: widget.apiService),
          const SizedBox(height: 16),

          DebugConfigCard(apiService: widget.apiService),
          const SizedBox(height: 16),

          if (widget.apiService.isAdmin || widget.apiService.canUseAdminPage('users')) GuestLinksCard(apiService: widget.apiService),

          // Season rollover wizard (#98), admins only.
          if (widget.apiService.isAdmin && widget.apiService.hasFeature('season_rollover')) ...[
            ObsidianGlassCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.event_repeat_rounded, color: ObsidianUITheme.primaryAccent),
                title: Text(context.tr('rollover.title', 'Start new season'), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(context.tr('rollover.short', 'Switch seasons safely; undo for 7 days.')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SeasonRolloverScreen(apiService: widget.apiService))),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Language Selector Card
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.language_rounded,
                        color: ObsidianUITheme.primaryAccent),
                    const SizedBox(width: 8),
                    Text(
                      context.tr('settings.language'),
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: primaryTextColor),
                    ),
                    _helpTip(
                      context.tr('settings.language_tip', 'Changes the display language for menus, forms, and labels across the app.'),
                      secondaryTextColor,
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.tr('settings.language_subtitle'),
                              style: TextStyle(
                                  fontSize: 12, color: secondaryTextColor)),
                        ],
                      ),
                    ),
                    DropdownButton<String>(
                      value: widget.apiService.currentLocale.languageCode,
                      dropdownColor: ObsidianUITheme.getSurfaceColor(context),
                      style: TextStyle(
                          color: primaryTextColor, fontWeight: FontWeight.bold),
                      underline: Container(
                          height: 2, color: ObsidianUITheme.primaryAccent),
                      items: const [
                        DropdownMenuItem(
                            value: 'en', child: Text('English')),
                        DropdownMenuItem(
                            value: 'es', child: Text('Español')),
                        DropdownMenuItem(
                            value: 'he', child: Text('עברית')),
                        DropdownMenuItem(
                            value: 'tr', child: Text('Türkçe')),
                      ],
                      onChanged: (newLang) {
                        if (newLang != null) {
                          widget.apiService.setLocale(Locale(newLang));
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // UI Mode & Interface Density Card
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.devices_rounded,
                        color: ObsidianUITheme.primaryAccent),
                    const SizedBox(width: 8),
                    Flexible(child: Text(
                      'Interface & Layout Mode',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: primaryTextColor),
                    )),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                AdaptiveSettingRow(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Layout Experience',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: primaryTextColor)),
                          const SizedBox(height: 2),
                          Text(
                            'Choose between compact data-focused PC layout and large-button touch UI.',
                            style: TextStyle(
                                fontSize: 12, color: secondaryTextColor),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ValueListenableBuilder<String>(
                      valueListenable: widget.apiService.uiModeNotifier,
                      builder: (context, currentMode, _) {
                        return DropdownButton<String>(
                          isExpanded: true,
                          value: currentMode,
                          dropdownColor:
                              ObsidianUITheme.getSurfaceColor(context),
                          style: TextStyle(
                              color: primaryTextColor,
                              fontWeight: FontWeight.bold),
                          underline: Container(
                              height: 2, color: ObsidianUITheme.primaryAccent),
                          items: const [
                            DropdownMenuItem(
                                value: 'auto',
                                child: Text('Auto (Window Width)')),
                            DropdownMenuItem(
                                value: 'mobile',
                                child: Text('Mobile Touch UI')),
                            DropdownMenuItem(
                                value: 'desktop',
                                child: Text('PC Desktop Data-Dense')),
                          ],
                          onChanged: (newMode) async {
                            if (newMode != null) {
                              await widget.apiService.setUiMode(newMode);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        'Interface layout set to: ${newMode.toUpperCase()}'),
                                    backgroundColor:
                                        ObsidianUITheme.primaryAccent,
                                    duration: const Duration(seconds: 2),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            }
                          },
                        );
                      },
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Desktop Multi-Tab Workspace',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: primaryTextColor)),
                          const SizedBox(height: 2),
                          Text(
                            'Enable browser-style tabs on desktop for multitasking across scouting, analytics, and chat.',
                            style: TextStyle(
                                fontSize: 12, color: secondaryTextColor),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ValueListenableBuilder<bool>(
                      valueListenable: widget.apiService.desktopTabsNotifier,
                      builder: (context, tabsEnabled, _) {
                        return Switch(
                          value: tabsEnabled,
                          activeTrackColor: ObsidianUITheme.primaryAccent,
                          activeThumbColor: Colors.white,
                          onChanged: (value) async {
                            await widget.apiService
                                .setDesktopTabsEnabled(value);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    value
                                        ? 'Desktop tabs enabled'
                                        : 'Desktop tabs disabled (reverted to classic view)',
                                  ),
                                  backgroundColor:
                                      ObsidianUITheme.primaryAccent,
                                  duration: const Duration(seconds: 2),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  context.tr('settings.keep_screen_on',
                                      'Keep Screen On While Scouting'),
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: primaryTextColor),
                                ),
                              ),
                              _helpTip(
                                context.tr('settings.keep_screen_on_tip', 'Prevents the screen from dimming or locking while a scouting form is open.'),
                                secondaryTextColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            context.tr(
                              'settings.keep_screen_on_desc',
                              'Stops the screen from dimming or locking while a match, pit, qualitative or prescouting form is open.',
                            ),
                            style: TextStyle(
                                fontSize: 12, color: secondaryTextColor),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ValueListenableBuilder<bool>(
                      valueListenable:
                          widget.apiService.keepScreenOnWhileScoutingNotifier,
                      builder: (context, keepOn, _) {
                        return Switch(
                          value: keepOn,
                          activeTrackColor: ObsidianUITheme.primaryAccent,
                          activeThumbColor: Colors.white,
                          onChanged: (value) => widget.apiService
                              .setKeepScreenOnWhileScouting(value),
                        );
                      },
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                SlackPreferenceTile(apiService: widget.apiService),
                Divider(color: borderColor, height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  context.tr('settings.review_before_submit',
                                      'Review Before Submitting'),
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: primaryTextColor),
                                ),
                              ),
                              _helpTip(
                                context.tr('settings.review_before_submit_tip', 'Shows a confirmation summary before finalizing and uploading a scouting entry.'),
                                secondaryTextColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            context.tr(
                              'settings.review_before_submit_desc',
                              'Shows an overview of the entry so you can check it before it is saved.',
                            ),
                            style: TextStyle(
                                fontSize: 12, color: secondaryTextColor),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ValueListenableBuilder<bool>(
                      valueListenable:
                          widget.apiService.reviewBeforeSubmitNotifier,
                      builder: (context, reviewOn, _) {
                        return Switch(
                          value: reviewOn,
                          activeTrackColor: ObsidianUITheme.primaryAccent,
                          activeThumbColor: Colors.white,
                          onChanged: (value) =>
                              widget.apiService.setReviewBeforeSubmit(value),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Non-Scouting Tools (personal, saved to the account so it follows the user to the website)
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.handyman_rounded,
                        color: ObsidianUITheme.primaryAccent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr('settings.non_scouting_tools',
                            'Non-Scouting Tools'),
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: primaryTextColor),
                      ),
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                ValueListenableBuilder<int>(
                  valueListenable: widget.apiService.permissionsNotifier,
                  builder: (context, _, __) {
                    final enabled = widget.apiService.nonScoutingToolsEnabled;
                    return Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      context.tr('settings.non_scouting_tools_toggle',
                                          'Show non-scouting tools'),
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: primaryTextColor),
                                    ),
                                  ),
                                  _helpTip(
                                    context.tr('settings.non_scouting_tools_tip', 'Shows drive-team utilities like Match Checklist and Battery Tracker in the menu.'),
                                    secondaryTextColor,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.tr(
                                  'settings.non_scouting_tools_desc',
                                  'Adds a Non-Scouting Tools section to the menu with drive-team tools such as the Match Checklist for pre-match and on-the-field checks.',
                                ),
                                style: TextStyle(
                                    fontSize: 12, color: secondaryTextColor),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        _savingNonScoutingTools
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : Switch(
                                value: enabled,
                                activeTrackColor: ObsidianUITheme.primaryAccent,
                                activeThumbColor: Colors.white,
                                onChanged: (value) =>
                                    _setNonScoutingTools(value),
                              ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AiSettingsCard(apiService: widget.apiService),
          if (widget.apiService.isAdmin && widget.apiService.hasFeature(kAgentFeature))
            TeamAiSettingsCard(apiService: widget.apiService),
          const SizedBox(height: 16),
          // Gamepad & Game Controller Card
          ListenableBuilder(
            listenable: GamepadService.instance,
            builder: (context, _) {
              final gamepadService = GamepadService.instance;
              final devices = gamepadService.connectedDevices;
              final activeProfile = gamepadService.activeProfile;
              final isEnabled = activeProfile?.enabled ?? false;

              return ObsidianGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.sports_esports_rounded,
                            color: ObsidianUITheme.primaryAccent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Gamepad & Controller Setup',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: primaryTextColor),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: (devices.isNotEmpty && isEnabled)
                                ? ObsidianUITheme.successGreen
                                    .withValues(alpha: 0.15)
                                : ObsidianUITheme.warningOrange
                                    .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: (devices.isNotEmpty && isEnabled)
                                      ? ObsidianUITheme.successGreen
                                      : ObsidianUITheme.warningOrange,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                devices.isNotEmpty
                                    ? '${devices.length} Connected'
                                    : 'No Gamepad',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: (devices.isNotEmpty && isEnabled)
                                      ? ObsidianUITheme.successGreen
                                      : ObsidianUITheme.warningOrange,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Divider(color: borderColor, height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PS4 / Xbox / Gamepad Scouting',
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: primaryTextColor),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                activeProfile != null
                                    ? 'Active Profile: ${activeProfile.name} (${activeProfile.bindings.length} bindings, ${activeProfile.controllerType.toUpperCase()})'
                                    : 'Bind buttons & analog triggers to scouting fields with repeat-on-hold.',
                                style: TextStyle(
                                    fontSize: 12, color: secondaryTextColor),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ObsidianUITheme.primaryAccent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              vertical: 12, horizontal: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.settings_input_component_rounded,
                            size: 20),
                        label: const Text(
                          'Configure Controller Mappings & Triggers',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (ctx) => GamepadSettingsScreen(
                                  apiService: widget.apiService),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 16),

          // Network Request Timeout Card
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.timer_outlined,
                        color: ObsidianUITheme.primaryAccent),
                    const SizedBox(width: 8),
                    Flexible(child: Text(
                      'Network Request Timeout',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: primaryTextColor),
                    )),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                AdaptiveSettingRow(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('HTTP & Sync Timeout',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: primaryTextColor)),
                          const SizedBox(height: 2),
                          Text(
                            'Duration before requests abort and fall back to offline cache.',
                            style: TextStyle(
                                fontSize: 12, color: secondaryTextColor),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ValueListenableBuilder<int>(
                      valueListenable: widget.apiService.timeoutNotifier,
                      builder: (context, currentTimeout, _) {
                        final allowedTimeouts = [3, 6, 10, 15, 20, 30];
                        final effectiveValue =
                            allowedTimeouts.contains(currentTimeout)
                                ? currentTimeout
                                : 6;

                        return DropdownButton<int>(
                          isExpanded: true,
                          value: effectiveValue,
                          dropdownColor:
                              ObsidianUITheme.getSurfaceColor(context),
                          style: TextStyle(
                              color: primaryTextColor,
                              fontWeight: FontWeight.bold),
                          underline: Container(
                              height: 2, color: ObsidianUITheme.primaryAccent),
                          items: const [
                            DropdownMenuItem(
                                value: 3, child: Text('3s (Fast / Local)')),
                            DropdownMenuItem(
                                value: 6, child: Text('6s (Standard)')),
                            DropdownMenuItem(
                                value: 10, child: Text('10s (Crowded Wi-Fi)')),
                            DropdownMenuItem(
                                value: 15, child: Text('15s (Slow Arena LTE)')),
                            DropdownMenuItem(
                                value: 20, child: Text('20s (High Latency)')),
                            DropdownMenuItem(
                                value: 30, child: Text('30s (Maximum)')),
                          ],
                          onChanged: (newTimeout) async {
                            if (newTimeout != null) {
                              await widget.apiService
                                  .setRequestTimeoutSeconds(newTimeout);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        'Request timeout set to ${newTimeout}s'),
                                    backgroundColor:
                                        ObsidianUITheme.primaryAccent,
                                    duration: const Duration(seconds: 2),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            }
                          },
                        );
                      },
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                ValueListenableBuilder<int>(
                  valueListenable: LinkQuality.instance.statsVersion,
                  builder: (context, _, __) {
                    final stats = LinkQuality.instance.stats;
                    final speed = stats.kbps != null
                        ? 'about ${stats.kbps} kbps'
                        : 'not measured yet';
                    final latency = stats.rttMs != null
                        ? ', ${stats.rttMs} ms response time'
                        : '';
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(context.tr('settings.slow_connection_mode', 'Slow Connection Mode'),
                                        style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: primaryTextColor)),
                                  ),
                                  _helpTip(
                                    context.tr('settings.slow_connection_mode_tip', 'Prioritizes uploads, defers bulk downloads, and computes analytics locally when signal is weak.'),
                                    secondaryTextColor,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Uploads first, bulk data later, analytics computed on this device. '
                                '${stats.low ? 'On' : 'Off'} right now. Connection: $speed$latency.',
                                style: TextStyle(
                                    fontSize: 12, color: secondaryTextColor),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        DropdownButton<LowBandwidthMode>(
                          value: stats.mode,
                          dropdownColor:
                              ObsidianUITheme.getSurfaceColor(context),
                          style: TextStyle(
                              color: primaryTextColor,
                              fontWeight: FontWeight.bold),
                          underline: Container(
                              height: 2, color: ObsidianUITheme.primaryAccent),
                          items: const [
                            DropdownMenuItem(
                                value: LowBandwidthMode.auto,
                                child: Text('Automatic')),
                            DropdownMenuItem(
                                value: LowBandwidthMode.on,
                                child: Text('Always on')),
                            DropdownMenuItem(
                                value: LowBandwidthMode.off,
                                child: Text('Off')),
                          ],
                          onChanged: (mode) {
                            if (mode != null)
                              LinkQuality.instance.setMode(mode);
                          },
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Pre-event checklist (admins; the card hides itself when the server doesn't answer)
          if (widget.apiService.hasPageAccess('admin-settings'))
            EventReadinessCard(apiService: widget.apiService),

          // Form Configuration Editor Card (Admin / Config Editor page access)
          if (widget.apiService.hasPageAccess('admin-settings') ||
              widget.apiService.hasPageAccess('config-editor')) ...[
            ObsidianGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.tune_rounded,
                                color: ObsidianUITheme.primaryAccent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Scouting Forms Editor',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: primaryTextColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (widget.onNavigateConfigEditor != null)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ObsidianUITheme.primaryAccent,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.edit_note_rounded,
                              color: Colors.white, size: 18),
                          label: const Text('Open Editor',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                          onPressed: widget.onNavigateConfigEditor,
                        ),
                    ],
                  ),
                  Divider(color: borderColor, height: 24),
                  Text(
                    'Customize field inputs, numeric ranges, double-stepping, scoring points, dropdown options, and form schemas for Match, Pit, and Qualitative scouting.',
                    style: TextStyle(fontSize: 12, color: secondaryTextColor),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: widget.onNavigateConfigEditor,
                          child: Text('Match Form',
                              style: TextStyle(
                                  color: primaryTextColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: widget.onNavigateConfigEditor,
                          child: Text('Pit Form',
                              style: TextStyle(
                                  color: primaryTextColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: widget.onNavigateConfigEditor,
                          child: Text('Qual Form',
                              style: TextStyle(
                                  color: primaryTextColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: Icon(Icons.history_rounded,
                              size: 14, color: ObsidianUITheme.primaryAccent),
                          label: Text('Schema History',
                              style: TextStyle(
                                  color: ObsidianUITheme.primaryAccent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold)),
                          onPressed: widget.onNavigateConfigEditor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.transform_rounded,
                              size: 14, color: ObsidianUITheme.defaultPrimaryAccent),
                          label: const Text('Data Migration',
                              style: TextStyle(
                                  color: ObsidianUITheme.defaultPrimaryAccent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold)),
                          onPressed: widget.onNavigateConfigEditor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // User Management Card (Admin access)
          if (widget.apiService.hasPageAccess('users')) ...[
            ObsidianGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.manage_accounts_rounded,
                                color: ObsidianUITheme.primaryAccent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr('users.title', 'User Management'),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: primaryTextColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (widget.onNavigateUsers != null)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ObsidianUITheme.primaryAccent,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.people_alt_rounded,
                              color: Colors.white, size: 18),
                          label: Text(
                              context.tr('users.manage_users', 'Manage Users'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                          onPressed: widget.onNavigateUsers,
                        ),
                    ],
                  ),
                  Divider(color: borderColor, height: 24),
                  Text(
                    'Create scout accounts, manage role permissions (Scout, Analytics, Admin), reset passwords, and update profiles.',
                    style: TextStyle(fontSize: 12, color: secondaryTextColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Shared API Keys Card (Superadmin, servers with shared keys only)
          if (_showSharedApiKeys) ...[
            ObsidianGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.key_rounded,
                                color: ObsidianUITheme.warningOrange),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr('shared_keys.title', 'Shared API Keys'),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: primaryTextColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ObsidianUITheme.warningOrange,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        icon: const Icon(Icons.edit_rounded,
                            color: Colors.white, size: 18),
                        label: const Text('Edit Keys',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 12)),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (ctx) => SharedApiKeysScreen(
                                apiService: widget.apiService),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Divider(color: borderColor, height: 24),
                  Text(
                    'Beta: TBA, FIRST and Match 13 keys that teams without their own fall back to.',
                    style: TextStyle(fontSize: 12, color: secondaryTextColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Load Profiler Card (Superadmin access)
          if (widget.apiService.hasPageAccess('load-profiler')) ...[
            ObsidianGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.speed_rounded,
                                color: ObsidianUITheme.warningOrange),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr(
                                    'nav.load-profiler',
                                    context.tr(
                                        'nav.load_profiler', 'Load Profiler')),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: primaryTextColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (widget.onNavigateLoadProfiler != null)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ObsidianUITheme.warningOrange,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.analytics_rounded,
                              color: Colors.white, size: 18),
                          label: const Text('Open Profiler',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                          onPressed: widget.onNavigateLoadProfiler,
                        ),
                    ],
                  ),
                  Divider(color: borderColor, height: 24),
                  Text(
                    'Analyze real server load, request rates, response times, and split live refresh traffic across cluster nodes.',
                    style: TextStyle(fontSize: 12, color: secondaryTextColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Redis Cache Status & Topology Card (Superadmin access)
          if (widget.apiService.hasPageAccess('redis-status')) ...[
            ObsidianGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.memory_rounded,
                                color: ObsidianUITheme.errorRed),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr(
                                    'nav.redis-status',
                                    context.tr('nav.redis_status',
                                        'Redis Cache')),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: primaryTextColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (widget.onNavigateRedisStatus != null)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ObsidianUITheme.errorRed,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.memory_rounded,
                              color: Colors.white, size: 18),
                          label: Text(
                              context.tr('redis.open', 'Open Redis'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                          onPressed: widget.onNavigateRedisStatus,
                        ),
                    ],
                  ),
                  Divider(color: borderColor, height: 24),
                  Text(
                    context.tr('redis.settings_desc',
                        'Real-time memory auto-sizing, zero-downtime leader election, and sub-millisecond cache telemetry.'),
                    style: TextStyle(fontSize: 12, color: secondaryTextColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Server Analytics & Insights Card (Superadmin access)
          if (widget.apiService.hasPageAccess('server-insights')) ...[
            ObsidianGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.insights_rounded,
                                color: ObsidianUITheme.successGreen),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr('nav.server_insights',
                                    'Server Insights'),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: primaryTextColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (widget.onNavigateServerInsights != null)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ObsidianUITheme.successGreen,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.analytics_rounded,
                              color: Colors.white, size: 18),
                          label: Text(
                              context.tr('server_insights.open', 'Open Insights'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                          onPressed: widget.onNavigateServerInsights,
                        ),
                    ],
                  ),
                  Divider(color: borderColor, height: 24),
                  Text(
                    context.tr('server_insights.settings_desc',
                        'Monitor database connection pools, WebSocket churn, client platforms, tail latency (p95/p99), and JVM thread dumps.'),
                    style: TextStyle(fontSize: 12, color: secondaryTextColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Error & Bug Reports Card (Superadmin access)
          if (widget.apiService.hasPageAccess('error-reports')) ...[
            ObsidianGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.bug_report_rounded,
                                color: ObsidianUITheme.errorRed),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                context.tr(
                                    'nav.error_reports', 'Error Reports'),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: primaryTextColor),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (widget.onNavigateErrorReports != null)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ObsidianUITheme.errorRed,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: const Icon(Icons.troubleshoot_rounded,
                              color: Colors.white, size: 18),
                          label: const Text('View Reports',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                          onPressed: widget.onNavigateErrorReports,
                        ),
                    ],
                  ),
                  Divider(color: borderColor, height: 24),
                  Text(
                    'Inspect cluster server exceptions, client JavaScript error logs, stack traces, and manage resolutions.',
                    style: TextStyle(fontSize: 12, color: secondaryTextColor),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Cache Manager Section
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.folder_zip_rounded,
                              color: ObsidianUITheme.primaryAccent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.tr('settings.offline_cache'),
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: primaryTextColor),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${(_totalBytes / 1024).toStringAsFixed(1)} KB ${context.tr("dashboard.total")}',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: ObsidianUITheme.primaryAccent),
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                if (_isLoadingCache)
                  Center(
                      child: Padding(
                          padding: EdgeInsets.all(16.0),
                          child: CircularProgressIndicator(
                              color: ObsidianUITheme.primaryAccent)))
                else if (_cacheSummary.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12.0),
                    child: Text(context.tr('settings.no_cache'),
                        style:
                            TextStyle(color: tertiaryTextColor, fontSize: 13)),
                  )
                else
                  Column(
                    children: _cacheSummary.entries.map((entry) {
                      final name = _formatKeyName(entry.key);
                      final kb = (entry.value / 1024).toStringAsFixed(1);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  const Icon(Icons.check_circle_outline_rounded,
                                      color: ObsidianUITheme.successGreen, size: 16),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      name,
                                      style: TextStyle(
                                          color: primaryTextColor,
                                          fontSize: 13),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text('$kb KB',
                                style: TextStyle(
                                    color: tertiaryTextColor,
                                    fontSize: 12,
                                    fontFamily: 'monospace')),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ObsidianUITheme.primaryAccent,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _isSyncing ? null : _handleSyncNow,
                        icon: _isSyncing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.sync_rounded,
                                color: Colors.white, size: 20),
                        label: Text(
                          _isSyncing
                              ? context.tr('dashboard.quick_sync')
                              : context.tr('settings.sync_now'),
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: ObsidianUITheme.errorRed),
                        padding: const EdgeInsets.symmetric(
                            vertical: 12, horizontal: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _handleClearCache,
                      icon: const Icon(Icons.delete_sweep_rounded,
                          color: ObsidianUITheme.errorRed, size: 20),
                      label: Text(context.tr('graphs.clear_all'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: ObsidianUITheme.errorRed,
                              fontWeight: FontWeight.bold)),
                    )),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Server Endpoint Card
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.dns_rounded,
                        color: ObsidianUITheme.primaryAccent),
                    const SizedBox(width: 8),
                    Flexible(child: Text(
                      context.tr('login.server_url'),
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: primaryTextColor),
                    )),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(context.tr('settings.active_server'),
                              style: TextStyle(
                                  fontSize: 12, color: secondaryTextColor)),
                          const SizedBox(height: 2),
                          Text(
                            widget.apiService.serverUrl,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: primaryTextColor,
                                fontFamily: 'monospace'),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.edit_rounded,
                          color: ObsidianUITheme.primaryAccent),
                      onPressed: _showEditServerUrlDialog,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Biometric / Passkey Security Card (only visible if supported by hardware)
          if (_isBiometricAvailable) ...[
            ObsidianGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.fingerprint_rounded,
                          color: ObsidianUITheme.primaryAccent),
                      const SizedBox(width: 8),
                      Flexible(child: Text(
                        'Passkey & Biometric Security',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: primaryTextColor),
                      )),
                    ],
                  ),
                  Divider(color: borderColor, height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Biometric Sign-In',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: primaryTextColor),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Use Fingerprint, Face ID, or Windows Hello to sign in without typing your password.',
                              style: TextStyle(
                                  fontSize: 12, color: secondaryTextColor),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Switch(
                        value: _isBiometricEnrolled,
                        activeThumbColor: ObsidianUITheme.primaryAccent,
                        onChanged: _handleToggleBiometric,
                      ),
                    ],
                  ),
                  if (_isBiometricEnrolled) ...[
                    Divider(color: borderColor, height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Require Passkey on Launch',
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: primaryTextColor),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Lock the app and require biometric authentication immediately when ObsidianScout opens.',
                                style: TextStyle(
                                    fontSize: 12, color: secondaryTextColor),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Switch(
                          value: _requirePasskeyOnLaunch,
                          activeThumbColor: ObsidianUITheme.primaryAccent,
                          onChanged: _handleToggleRequireOnLaunch,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Active Sessions Card
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(Icons.devices_rounded,
                              color: ObsidianUITheme.primaryAccent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Active Sessions',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: primaryTextColor),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: _isLoadingSessions
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: ObsidianUITheme.primaryAccent))
                          : Icon(Icons.refresh_rounded,
                              color: ObsidianUITheme.primaryAccent, size: 20),
                      tooltip: 'Refresh Sessions',
                      onPressed: _isLoadingSessions ? null : _loadSessions,
                    ),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                Text(
                  'Manage devices signed in to your account. You can revoke sessions from other devices at any time.',
                  style: TextStyle(fontSize: 12, color: secondaryTextColor),
                ),
                const SizedBox(height: 12),
                if (_isLoadingSessions && _sessions.isEmpty)
                  Center(
                    child: Padding(
                      padding: EdgeInsets.all(16.0),
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: ObsidianUITheme.primaryAccent),
                    ),
                  )
                else if (_sessions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Text(
                      'No active sessions found.',
                      style: TextStyle(
                          fontSize: 13,
                          color: secondaryTextColor,
                          fontStyle: FontStyle.italic),
                    ),
                  )
                else ...[
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _sessions.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final session = _sessions[index];
                      final isCurrent = session['isCurrent'] == true;
                      final clientType =
                          session['clientType']?.toString() ?? 'web';
                      final deviceName =
                          session['deviceName']?.toString() ?? 'Unknown Device';
                      final ipAddress =
                          session['ipAddress']?.toString() ?? 'Unknown IP';
                      final lastActiveAt = session['lastActiveAt']?.toString();
                      final sessionId = session['id']?.toString() ?? '';

                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? ObsidianUITheme.primaryAccent
                                  .withValues(alpha: 0.08)
                              : ObsidianUITheme.getSurfaceColor(context)
                                  .withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                          border: Border.all(
                            color: isCurrent
                                ? ObsidianUITheme.primaryAccent
                                    .withValues(alpha: 0.4)
                                : borderColor,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: isCurrent
                                    ? ObsidianUITheme.primaryAccent
                                        .withValues(alpha: 0.2)
                                    : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                              ),
                              child: Icon(
                                _getDeviceIcon(clientType, deviceName),
                                color: isCurrent
                                    ? ObsidianUITheme.primaryAccent
                                    : secondaryTextColor,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          deviceName,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                            color: primaryTextColor,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (isCurrent) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: ObsidianUITheme.successGreen
                                                .withValues(alpha: 0.2),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            border: Border.all(
                                                color: ObsidianUITheme.successGreen
                                                    .withValues(alpha: 0.4)),
                                          ),
                                          child: const Text(
                                            'This Device',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: ObsidianUITheme.successGreen,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '$ipAddress • Last active ${_formatSessionTime(lastActiveAt)}',
                                    style: TextStyle(
                                        fontSize: 11,
                                        color: secondaryTextColor),
                                  ),
                                ],
                              ),
                            ),
                            if (!isCurrent && sessionId.isNotEmpty)
                              IconButton(
                                icon: const Icon(Icons.logout_rounded,
                                    color: ObsidianUITheme.errorRed, size: 20),
                                tooltip: 'Revoke this session',
                                onPressed: _isRevokingSession
                                    ? null
                                    : () =>
                                        _revokeSession(sessionId, deviceName),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (_sessions.any((s) => s['isCurrent'] != true)) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side:
                              const BorderSide(color: ObsidianUITheme.errorRed),
                          padding: const EdgeInsets.symmetric(
                              vertical: 10, horizontal: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed:
                            _isRevokingSession ? null : _revokeAllOtherSessions,
                        icon: const Icon(Icons.phonelink_erase_rounded,
                            color: ObsidianUITheme.errorRed, size: 18),
                        label: const Text(
                          'Revoke All Other Sessions',
                          style: TextStyle(
                              color: ObsidianUITheme.errorRed,
                              fontWeight: FontWeight.bold,
                              fontSize: 13),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // App Updates Card (GitHub installs only; store installs are updated by their store)
          if (_canSelfUpdate) ...[
            ObsidianGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.system_update_rounded,
                          color: ObsidianUITheme.primaryAccent),
                      const SizedBox(width: 8),
                      Flexible(child: Text(
                        context.tr('app_update.settings_title', 'App Updates'),
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: primaryTextColor),
                      )),
                    ],
                  ),
                  Divider(color: borderColor, height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                context.tr('app_update.installed_version',
                                    'Installed version'),
                                style: TextStyle(
                                    fontSize: 12, color: secondaryTextColor)),
                            const SizedBox(height: 2),
                            Text(
                              AppUpdateService.installedVersion,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: primaryTextColor,
                                  fontFamily: 'monospace'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ObsidianUITheme.primaryAccent,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed:
                            _isCheckingForUpdate ? null : _checkForUpdateNow,
                        icon: _isCheckingForUpdate
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.refresh_rounded,
                                color: Colors.white, size: 18),
                        label: Text(
                            context.tr('app_update.check_now',
                                'Check for Updates'),
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Send the Wear OS app to a paired watch (Android, shown only while a watch is connected)
          WatchInstallCard(refreshToken: _watchRefresh),

          // Account & Logout Card
          ObsidianGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.person_pin_rounded,
                        color: ObsidianUITheme.primaryAccent),
                    const SizedBox(width: 8),
                    Flexible(child: Text(
                      context.tr('settings.account_session'),
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: primaryTextColor),
                    )),
                  ],
                ),
                Divider(color: borderColor, height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          ObsidianUserAvatar(
                            profilePicture:
                                widget.apiService.currentUser?.profilePicture,
                            username: widget.apiService.savedUsername.isNotEmpty
                                ? widget.apiService.savedUsername
                                : (widget.apiService.currentUser?.username ??
                                    'Operator'),
                            size: 42,
                            serverUrl: widget.apiService.currentServerUrl,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.apiService.savedUsername.isNotEmpty
                                      ? widget.apiService.savedUsername
                                      : (widget.apiService.currentUser
                                              ?.username ??
                                          'Operator'),
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: primaryTextColor),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                    'Session: ${context.tr("connection.online")}',
                                    style: const TextStyle(
                                        fontSize: 12,
                                        color: ObsidianUITheme.successGreen)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            ObsidianUITheme.errorRed.withValues(alpha: 0.8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: widget.onLogout,
                      icon: const Icon(Icons.logout_rounded,
                          color: Colors.white, size: 18),
                      label: Text(context.tr('settings.logout'),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                    )),
                  ],
                ),
                LegalLinks(serverUrl: () => widget.apiService.currentServerUrl),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _helpTip(String message, Color color) {
    return Tooltip(
      message: message,
      child: Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Icon(Icons.info_outline_rounded, size: 16, color: color),
      ),
    );
  }

  Widget _a11yPreviewChip({
    required String label,
    required Color color,
    required Color surface,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
