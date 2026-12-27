import '../services/user_export_service.dart';
import 'dart:async';
import '../theme/obsidian_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../widgets/obsidian_page_header.dart';
import 'package:image_picker/image_picker.dart';
import '../l10n/app_localizations.dart';
import '../models/account_rules.dart';
import '../models/config_models.dart';
import '../services/api_service.dart';
import '../services/image_utils.dart';
import '../theme/obsidian_responsive.dart';
import '../theme/obsidian_ui_theme.dart';
import '../widgets/guest_links_card.dart';
import '../widgets/obsidian_glass_card.dart';
import '../widgets/obsidian_user_avatar.dart';
import '../widgets/ported_page_kit.dart' show confirmPortedAction;

class UsersScreen extends StatefulWidget {
  final ApiService apiService;
  final bool isVisible;
  final bool isBarsVisible;

  const UsersScreen({
    super.key,
    required this.apiService,
    this.isVisible = true,
    this.isBarsVisible = true,
  });

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final List<UserModel> _users = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = false;
  String? _errorMessage;

  // Pagination & Filtering state
  static const int _limit = 50;
  int _offset = 0;
  String _searchQuery = '';
  String _teamFilter = '';
  String _programFilter = '';
  String _roleFilter = '';
  String _sortBy = 'team'; // 'username', 'email', 'team', 'role', 'created', 'lastLogin'
  String _sortDir = 'asc'; // 'asc', 'desc'

  Timer? _debounceTimer;

  // Create User Form Controllers
  final _createFormKey = GlobalKey<FormState>();
  final _createUsernameController = TextEditingController();
  final _createEmailController = TextEditingController();
  final _createTeamController = TextEditingController();
  final _createPasswordController = TextEditingController();
  String _createRole = 'SCOUT';
  List<String> _createCustomPages = [];
  bool _isCreatingUser = false;
  bool _isCreateFormExpanded = false;

  // Filter Controllers
  final _searchController = TextEditingController();
  final _teamFilterController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initDefaults();
    _loadUsers();
  }

  void _initDefaults() {
    final caller = widget.apiService.currentUser;
    final isSuperAdmin = caller?.isSuperAdmin ?? (widget.apiService.currentUserRole == 'SUPERADMIN');
    if (!isSuperAdmin && caller != null) {
      _createTeamController.text = caller.teamNumber.toString();
    }
  }

  @override
  void didUpdateWidget(covariant UsersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      _loadUsers();
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _createUsernameController.dispose();
    _createEmailController.dispose();
    _createTeamController.dispose();
    _createPasswordController.dispose();
    _searchController.dispose();
    _teamFilterController.dispose();
    super.dispose();
  }

  bool get _isSuperAdmin {
    final caller = widget.apiService.currentUser;
    return caller?.isSuperAdmin ?? (widget.apiService.currentUserRole == 'SUPERADMIN');
  }

  bool get _isAdmin {
    final caller = widget.apiService.currentUser;
    return _isSuperAdmin || (caller?.isAdmin ?? (widget.apiService.currentUserRole == 'ADMIN')) ||
        widget.apiService.canUseAdminPage('users');
  }

  /// A CUSTOM user given the Users page: manages scout-level accounts and hands out only their own pages.
  bool get _isCustomManager {
    final caller = widget.apiService.currentUser;
    return (caller?.role ?? widget.apiService.currentUserRole).toUpperCase() == 'CUSTOM';
  }

  /// Pages the caller may hand out; null means every page.
  Set<String>? get _grantablePages =>
      _isCustomManager ? (widget.apiService.currentSettings?.customPages ?? const <String>[]).toSet() : null;

  Future<void> _loadUsers({bool append = false}) async {
    if (!_isAdmin) {
      setState(() => _isLoading = false);
      return;
    }

    if (!append) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _offset = 0;
      });
    } else {
      setState(() {
        _isLoadingMore = true;
      });
    }

    try {
      final teamNum = int.tryParse(_teamFilter.trim());
      final res = await widget.apiService.getAdminUsers(
        q: _searchQuery.isNotEmpty ? _searchQuery : null,
        teamNumber: _isSuperAdmin ? teamNum : null,
        program: _isSuperAdmin && _programFilter.isNotEmpty ? _programFilter : null,
        role: _roleFilter.isNotEmpty ? _roleFilter : null,
        limit: _limit,
        offset: _offset,
        sortBy: _sortBy,
        sortDir: _sortDir,
      );

      if (!mounted) return;

      if (res.isSuccess && res.data != null) {
        final fetched = res.data!;
        setState(() {
          if (!append) {
            _users.clear();
          }
          _users.addAll(fetched);
          _offset += fetched.length;
          _hasMore = fetched.length == _limit;
          _isLoading = false;
          _isLoadingMore = false;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
          if (!append) {
            _errorMessage = res.message ?? 'Failed to load users';
          }
        });
        if (append && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res.message ?? 'Failed to load more users')),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
        if (!append) {
          _errorMessage = e.toString();
        }
      });
    }
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _searchQuery = val.trim();
      _loadUsers(append: false);
    });
  }

  void _onTeamFilterChanged(String val) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _teamFilter = val.trim();
      _loadUsers(append: false);
    });
  }

  void _resetFilters() {
    setState(() {
      _searchQuery = '';
      _teamFilter = '';
      _programFilter = '';
      _roleFilter = '';
      _searchController.clear();
      _teamFilterController.clear();
    });
    _loadUsers(append: false);
  }

  void _toggleSort(String column) {
    setState(() {
      if (_sortBy == column) {
        _sortDir = _sortDir == 'asc' ? 'desc' : 'asc';
      } else {
        _sortBy = column;
        _sortDir = (column == 'created' || column == 'lastLogin') ? 'desc' : 'asc';
      }
    });
    _loadUsers(append: false);
  }

  Future<void> _handleCreateUser() async {
    if (!_createFormKey.currentState!.validate()) return;

    final caller = widget.apiService.currentUser;
    final teamNum = _isSuperAdmin
        ? (int.tryParse(_createTeamController.text.trim()) ?? caller?.teamNumber ?? 0)
        : (caller?.teamNumber ?? 0);

    if (teamNum <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please provide a valid team number')),
      );
      return;
    }

    setState(() => _isCreatingUser = true);

    final res = await widget.apiService.createAdminUser(
      username: _createUsernameController.text.trim(),
      teamNumber: teamNum,
      password: _createPasswordController.text,
      email: _createEmailController.text.trim(),
      program: caller?.program ?? widget.apiService.currentProgram,
      role: _createRole,
      customPages: _createRole == 'CUSTOM' ? _createCustomPages : null,
    );

    if (!mounted) return;
    setState(() => _isCreatingUser = false);

    if (res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.message ?? 'User created successfully'),
        ),
      );
      _createUsernameController.clear();
      _createEmailController.clear();
      _createPasswordController.clear();
      if (!_isSuperAdmin && caller != null) {
        _createTeamController.text = caller.teamNumber.toString();
      } else {
        _createTeamController.clear();
      }
      setState(() {
        _createRole = 'SCOUT';
        _createCustomPages = [];
      });
      _loadUsers(append: false);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ObsidianUITheme.errorRed,
          content: Text(res.message ?? 'Failed to create user'),
        ),
      );
    }
  }

  Future<void> _openEditModal(UserModel user) async {
    final caller = widget.apiService.currentUser;
    final callerRole = caller?.role ?? widget.apiService.currentUserRole;
    final canEdit = _isSuperAdmin || (!user.isSuperAdmin && user.teamNumber == caller?.teamNumber && !(_isCustomManager && user.isAdmin));

    if (!canEdit) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You do not have permission to edit this user')),
      );
      return;
    }

    final editUsernameCtrl = TextEditingController(text: user.username);
    final editEmailCtrl = TextEditingController(text: user.email ?? '');
    final editPasswordCtrl = TextEditingController();
    String editRole = user.role.toUpperCase();
    if (editRole.isEmpty) editRole = 'SCOUT';
    List<String> editCustomPages = List<String>.from(user.customPages);

    // Track pending avatar: null when explicitly removed, string when new photo uploaded, or null initially
    String? pendingAvatar = user.profilePicture;
    bool clearAvatar = false;
    bool isSaving = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setModalState) {
            final isDesktop = ObsidianResponsive.isDesktop(dialogCtx, overrideMode: widget.apiService.uiMode);
            final textColor = ObsidianUITheme.getPrimaryTextColor(dialogCtx);
            final subColor = ObsidianUITheme.getSecondaryTextColor(dialogCtx);
            final cardBg = ObsidianUITheme.getSurfaceColor(dialogCtx);

            final canChangeUsername = _isSuperAdmin;
            final canChangeRole = _isSuperAdmin || ((callerRole == 'ADMIN' || _isCustomManager) && !user.isSuperAdmin);

            return Dialog(
              backgroundColor: cardBg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(ObsidianTokens.radius)),
              child: Container(
                width: isDesktop ? 500 : double.infinity,
                constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.manage_accounts_rounded, color: ObsidianUITheme.primaryAccent, size: 24),
                            const SizedBox(width: 10),
                            Text(
                              dialogCtx.tr('users.edit_user', 'Edit User'),
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textColor),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    // Scrollable form
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Avatar preview & actions
                            Center(
                              child: Column(
                                children: [
                                  GestureDetector(
                                    onTap: isSaving ? null : () async {
                                      final res = await ImageProcessingUtils.pickAndProcessAvatar(
                                        source: ImageSource.gallery,
                                      );
                                      if (res != null) {
                                        setModalState(() {
                                          pendingAvatar = res.dataUrl;
                                          clearAvatar = false;
                                        });
                                      }
                                    },
                                    child: Stack(
                                      children: [
                                        ObsidianUserAvatar(
                                          profilePicture: clearAvatar ? null : pendingAvatar,
                                          username: editUsernameCtrl.text.isNotEmpty ? editUsernameCtrl.text : user.username,
                                          size: 80,
                                          serverUrl: widget.apiService.serverUrl,
                                          borderWidth: 2,
                                          borderColor: ObsidianUITheme.primaryAccent.withValues(alpha: 0.5),
                                        ),
                                        Positioned(
                                          bottom: 0,
                                          right: 0,
                                          child: Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: ObsidianUITheme.primaryAccent,
                                              shape: BoxShape.circle,
                                              border: Border.all(color: cardBg, width: 2),
                                            ),
                                            child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 14),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        icon: const Icon(Icons.photo_library_rounded, size: 16),
                                        label: Text(dialogCtx.tr('config.upload_photo', 'Upload photo'), style: const TextStyle(fontSize: 12)),
                                        onPressed: isSaving ? null : () async {
                                          final res = await ImageProcessingUtils.pickAndProcessAvatar(
                                            source: ImageSource.gallery,
                                          );
                                          if (res != null) {
                                            setModalState(() {
                                              pendingAvatar = res.dataUrl;
                                              clearAvatar = false;
                                            });
                                          }
                                        },
                                      ),
                                      if ((pendingAvatar != null && !clearAvatar)) ...[
                                        const SizedBox(width: 8),
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            foregroundColor: ObsidianUITheme.errorRed,
                                            visualDensity: VisualDensity.compact,
                                          ),
                                          icon: const Icon(Icons.delete_outline_rounded, size: 16),
                                          label: Text(dialogCtx.tr('config.remove', 'Remove'), style: const TextStyle(fontSize: 12)),
                                          onPressed: isSaving ? null : () {
                                            setModalState(() {
                                              pendingAvatar = null;
                                              clearAvatar = true;
                                            });
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Username
                            Text(dialogCtx.tr('index.username', 'Username'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subColor)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: editUsernameCtrl,
                              readOnly: !canChangeUsername,
                              decoration: InputDecoration(
                                hintText: 'Username',
                                isDense: true,
                                helperText: !canChangeUsername ? 'Only superadmins can change usernames' : null,
                                prefixIcon: const Icon(Icons.person_rounded, size: 20),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Email
                            Text(dialogCtx.tr('index.email', 'Email'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subColor)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: editEmailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                hintText: 'scout@example.com',
                                isDense: true,
                                prefixIcon: Icon(Icons.email_rounded, size: 20),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // New Password
                            Text(dialogCtx.tr('reset-password.new_password', 'New Password'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subColor)),
                            const SizedBox(height: 6),
                            TextField(
                              controller: editPasswordCtrl,
                              obscureText: true,
                              decoration: InputDecoration(
                                hintText: '••••••••',
                                isDense: true,
                                helperText: dialogCtx.tr('users.leave_blank_to_keep_the_curren', 'Leave blank to keep current password.'),
                                helperStyle: TextStyle(fontSize: 11, color: subColor),
                                prefixIcon: const Icon(Icons.lock_reset_rounded, size: 20),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Role selection (if permitted)
                            if (canChangeRole) ...[
                              Text(dialogCtx.tr('index.role', 'Role'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subColor)),
                              const SizedBox(height: 6),
                              DropdownButtonFormField<String>(
                                initialValue: editRole,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  prefixIcon: Icon(Icons.badge_rounded, size: 20),
                                ),
                                dropdownColor: cardBg,
                                items: [
                                  const DropdownMenuItem(value: 'SCOUT', child: Text('Scout')),
                                  const DropdownMenuItem(value: 'ANALYTICS', child: Text('Analytics')),
                                  DropdownMenuItem(value: 'CUSTOM', child: Text(dialogCtx.tr('users.custom_role', 'Custom'))),
                                  if (!_isCustomManager)
                                    const DropdownMenuItem(value: 'ADMIN', child: Text('Admin')),
                                  if (_isSuperAdmin)
                                    const DropdownMenuItem(value: 'SUPERADMIN', child: Text('Super Admin')),
                                ],
                                onChanged: isSaving ? null : (val) {
                                  if (val != null) {
                                    setModalState(() => editRole = val);
                                  }
                                },
                              ),
                              if (editRole == 'CUSTOM') ...[
                                const SizedBox(height: 14),
                                _buildCustomPagesPicker(
                                  dialogCtx,
                                  selected: editCustomPages,
                                  enabled: !isSaving,
                                  onChanged: (pages) => setModalState(() => editCustomPages = pages),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),
                    // Action Buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: isSaving ? null : () => Navigator.of(dialogCtx).pop(),
                          child: Text(dialogCtx.tr('events.cancel', 'Cancel')),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ObsidianUITheme.primaryAccent,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: isSaving
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.check_rounded, color: Colors.white, size: 18),
                          label: Text(
                            dialogCtx.tr('users.save_changes', 'Save changes'),
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                          onPressed: isSaving
                              ? null
                              : () async {
                                  final newUsername = editUsernameCtrl.text.trim();
                                  final newEmail = editEmailCtrl.text.trim();
                                  final newPassword = editPasswordCtrl.text;

                                  final navigator = Navigator.of(dialogCtx);
                                  final messenger = ScaffoldMessenger.of(context);

                                  // Same rules as the server: only validate what is actually being changed.
                                  final usernameError = (canChangeUsername && newUsername != user.username)
                                      ? AccountRules.validateUsername(newUsername)
                                      : null;
                                  final passwordError = newPassword.isNotEmpty ? AccountRules.validatePassword(newPassword) : null;
                                  final validationError = usernameError ?? passwordError;
                                  if (validationError != null) {
                                    messenger.showSnackBar(
                                      SnackBar(backgroundColor: ObsidianUITheme.errorRed, content: Text(validationError)),
                                    );
                                    return;
                                  }

                                  setModalState(() => isSaving = true);

                                  final res = await widget.apiService.updateAdminUser(
                                    user.id,
                                    username: canChangeUsername && newUsername != user.username ? newUsername : null,
                                    email: newEmail,
                                    password: newPassword.isNotEmpty ? newPassword : null,
                                    role: canChangeRole && editRole != user.role ? editRole : null,
                                    profilePicture: (!clearAvatar && pendingAvatar != null && pendingAvatar != user.profilePicture)
                                        ? pendingAvatar
                                        : null,
                                    clearProfilePicture: clearAvatar,
                                    customPages: canChangeRole && editRole == 'CUSTOM' ? editCustomPages : null,
                                  );

                                  if (!mounted) return;
                                  setModalState(() => isSaving = false);

                                  if (res.isSuccess) {
                                    if (dialogCtx.mounted) {
                                      navigator.pop();
                                    }
                                    messenger.showSnackBar(
                                      SnackBar(
                                        backgroundColor: Colors.green.shade700,
                                        content: Text(res.message ?? 'User updated successfully'),
                                      ),
                                    );
                                    _loadUsers(append: false);
                                  } else {
                                    messenger.showSnackBar(
                                      SnackBar(
                                        backgroundColor: ObsidianUITheme.errorRed,
                                        content: Text(res.message ?? 'Failed to update user'),
                                      ),
                                    );
                                  }
                                },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Export data (#87): starts a background export of everything the server holds about [user]; the download link
  /// arrives as a notification. Recorded in the security log.
  Future<void> _exportUser(UserModel user) async {
    final ok = await confirmPortedAction(context,
        title: context.tr('export.admin_button', 'Export data'),
        message: context.tr('export.admin_confirm_lazy', 'Export all data for {name}? It is made in the background and you get a notification with the download link. This is recorded in the security log.').replaceAll('{name}', user.username));
    if (!ok || !mounted) return;
    try {
      await UserExportService.start(widget.apiService, targetUserId: user.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.tr('export.started', "Making the export. You'll get a notification when it's ready."))));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))));
    }
  }

  Future<void> _handleDeleteUser(UserModel user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: ObsidianUITheme.errorRed),
            const SizedBox(width: 8),
            Text(context.tr('users.delete_user', 'Delete User')),
          ],
        ),
        content: Text(
          'Are you sure you want to delete the user "${user.username}"? Their submitted scouting data will be preserved under \'Deleted User\' on their team.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(context.tr('events.cancel', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: ObsidianUITheme.errorRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(context.tr('users.delete', 'Delete'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final caller = widget.apiService.currentUser;
    final isSelf = user.id == caller?.id;

    final res = await widget.apiService.deleteAdminUser(user.id);
    if (!mounted) return;

    if (res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text(res.message ?? 'User deleted successfully'),
        ),
      );
      if (isSelf) {
        await widget.apiService.logout();
      } else {
        _loadUsers(append: false);
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ObsidianUITheme.errorRed,
          content: Text(res.message ?? 'Failed to delete user'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isVisible) {
      return const SizedBox.shrink();
    }

    if (!_isAdmin) {
      return _buildAdminLockedScreen();
    }

    final isDesktop = ObsidianResponsive.isDesktop(context, overrideMode: widget.apiService.uiMode);
    final textColor = ObsidianUITheme.getPrimaryTextColor(context);

    return RefreshIndicator(
      onRefresh: () => _loadUsers(append: false),
      color: ObsidianUITheme.primaryAccent,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: EdgeInsets.only(
          left: isDesktop ? 24.0 : 16.0,
          right: isDesktop ? 24.0 : 16.0,
          top: isDesktop ? 16.0 : 4.0,
          bottom: widget.isBarsVisible ? 120.0 : 24.0,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1600.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ObsidianPageHeader(
                  title: context.tr('users.title', 'User Management'),
                  description: _isSuperAdmin
                      ? 'Manage user accounts and role permissions across all teams'
                      : 'Manage user accounts and roles on your team',
                ),

                // Create User Collapsible Section
                _buildCreateUserCard(isDesktop),
                const SizedBox(height: 16),

                // Only admins decide who joins the team; custom users who manage accounts don't get codes.
                if (widget.apiService.currentUser?.isAdmin ?? false) ...[
                  _buildCodesCard(),
                  const SizedBox(height: 16),
                ],

                GuestLinksCard(apiService: widget.apiService),

                // Search & Filter Controls Card
                _buildFilterBar(isDesktop),
                const SizedBox(height: 16),

                // Users content
                if (_isLoading)
                  Padding(
                    padding: const EdgeInsets.all(40.0),
                    child: Center(
                      child: CircularProgressIndicator(color: ObsidianUITheme.primaryAccent),
                    ),
                  )
                else if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: ObsidianUITheme.errorRed, size: 48),
                          const SizedBox(height: 12),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: textColor, fontSize: 14),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'),
                            onPressed: () => _loadUsers(append: false),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_users.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32.0),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.group_off_rounded, size: 48, color: ObsidianUITheme.getSecondaryTextColor(context)),
                          const SizedBox(height: 12),
                          Text(
                            'No users found.',
                            style: TextStyle(color: ObsidianUITheme.getSecondaryTextColor(context), fontSize: 15),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  if (isDesktop)
                    _buildDesktopTable()
                  else
                    _buildMobileList(),

                  if (_hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Center(
                        child: _isLoadingMore
                            ? CircularProgressIndicator(color: ObsidianUITheme.primaryAccent)
                            : ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: ObsidianUITheme.getSurfaceColor(context),
                                  side: BorderSide(color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.3)),
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                ),
                                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                                label: Text(context.tr('users.load_more', 'Load More')),
                                onPressed: () => _loadUsers(append: true),
                              ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAdminLockedScreen() {
    final textColor = ObsidianUITheme.getPrimaryTextColor(context);
    final subColor = ObsidianUITheme.getSecondaryTextColor(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: ObsidianGlassCard(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: ObsidianUITheme.errorRed.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.lock_rounded, color: ObsidianUITheme.errorRed, size: 48),
                ),
                const SizedBox(height: 16),
                Text(
                  context.tr('config.admin_only', 'Admin only'),
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: textColor),
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr('users.notice', 'You need admin access to manage users.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: subColor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCreateUserCard(bool isDesktop) {
    final textColor = ObsidianUITheme.getPrimaryTextColor(context);
    final subColor = ObsidianUITheme.getSecondaryTextColor(context);

    return ObsidianGlassCard(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _isCreateFormExpanded,
          onExpansionChanged: (expanded) => setState(() => _isCreateFormExpanded = expanded),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
            ),
            child: Icon(Icons.person_add_alt_1_rounded, color: ObsidianUITheme.primaryAccent, size: 20),
          ),
          title: Text(
            context.tr('users.create_user', 'Create user'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor),
          ),
          subtitle: Text(
            'Add a new user to your team',
            style: TextStyle(fontSize: 12, color: subColor),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Form(
                key: _createFormKey,
                child: Column(
                  children: [
                    if (isDesktop)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _buildUsernameField()),
                          const SizedBox(width: 12),
                          Expanded(child: _buildEmailField()),
                          const SizedBox(width: 12),
                          Expanded(child: _buildTeamField()),
                        ],
                      )
                    else ...[
                      _buildUsernameField(),
                      const SizedBox(height: 12),
                      _buildEmailField(),
                      const SizedBox(height: 12),
                      _buildTeamField(),
                    ],
                    const SizedBox(height: 12),
                    if (isDesktop)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: _buildPasswordField()),
                          const SizedBox(width: 12),
                          Expanded(child: _buildRoleDropdown()),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 24),
                              child: _buildCreateUserButton(),
                            ),
                          ),
                        ],
                      )
                    else ...[
                      _buildPasswordField(),
                      const SizedBox(height: 12),
                      _buildRoleDropdown(),
                      const SizedBox(height: 16),
                      _buildCreateUserButton(),
                    ],
                    if (_createRole == 'CUSTOM') ...[
                      const SizedBox(height: 16),
                      _buildCustomPagesPicker(
                        context,
                        selected: _createCustomPages,
                        enabled: !_isCreatingUser,
                        onChanged: (pages) => setState(() => _createCustomPages = pages),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUsernameField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('index.username', 'Username'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        TextFormField(
          controller: _createUsernameController,
          validator: (v) => AccountRules.validateUsername(v),
          decoration: const InputDecoration(
            hintText: 'e.g. scout_john',
            isDense: true,
            prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
          ),
        ),
      ],
    );
  }

  Widget _buildEmailField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('index.email', 'Email'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        TextFormField(
          controller: _createEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            hintText: 'scout@example.com',
            isDense: true,
            prefixIcon: Icon(Icons.email_outlined, size: 18),
          ),
        ),
      ],
    );
  }

  Widget _buildTeamField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('pitdata.csv.team_number', 'Team Number'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        TextFormField(
          controller: _createTeamController,
          readOnly: !_isSuperAdmin,
          keyboardType: TextInputType.number,
          validator: (v) => (v == null || int.tryParse(v.trim()) == null) ? 'Valid team # required' : null,
          decoration: InputDecoration(
            hintText: 'e.g. 254',
            isDense: true,
            prefixIcon: const Icon(Icons.tag_rounded, size: 18),
            helperText: !_isSuperAdmin ? 'Locked to your team' : null,
            helperStyle: const TextStyle(fontSize: 10),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('index.password', 'Password'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        TextFormField(
          controller: _createPasswordController,
          obscureText: true,
          validator: (v) => AccountRules.validatePassword(v),
          decoration: const InputDecoration(
            hintText: '••••••••',
            isDense: true,
            prefixIcon: Icon(Icons.lock_outline_rounded, size: 18),
          ),
        ),
      ],
    );
  }

  Widget _buildRoleDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.tr('index.role', 'Role'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        DropdownButtonFormField<String>(
          initialValue: _createRole,
          isExpanded: true,
          decoration: const InputDecoration(
            isDense: true,
            prefixIcon: Icon(Icons.badge_outlined, size: 18),
          ),
          dropdownColor: ObsidianUITheme.getSurfaceColor(context),
          items: [
            const DropdownMenuItem(value: 'SCOUT', child: Text('Scout')),
            const DropdownMenuItem(value: 'ANALYTICS', child: Text('Analytics')),
            DropdownMenuItem(value: 'CUSTOM', child: Text(context.tr('users.custom_role', 'Custom'))),
            if (!_isCustomManager)
              const DropdownMenuItem(value: 'ADMIN', child: Text('Admin')),
            if (_isSuperAdmin)
              const DropdownMenuItem(value: 'SUPERADMIN', child: Text('Super Admin')),
          ],
          onChanged: (val) {
            if (val != null) setState(() => _createRole = val);
          },
        ),
      ],
    );
  }

  /// Checkboxes for the pages a CUSTOM user can open, with shortcuts to copy a role's team page list.
  Widget _buildCustomPagesPicker(
    BuildContext ctx, {
    required List<String> selected,
    required bool enabled,
    required ValueChanged<List<String>> onChanged,
  }) {
    final subColor = ObsidianUITheme.getSecondaryTextColor(ctx);
    final settings = widget.apiService.currentSettings;
    // A CUSTOM manager can only change the pages they have; locked boxes keep what the user already had.
    final grantable = _grantablePages ?? customRoleGrantablePages.map((e) => e.key).toSet();
    final locked = selected.where((p) => !grantable.contains(p)).toList();
    void copyFrom(List<String> rolePages) => onChanged([...locked, ...rolePages.where(grantable.contains)]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(ctx.tr('users.custom_pages', 'Pages this user can open'),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: subColor)),
        const SizedBox(height: 4),
        Text(
          ctx.tr('users.custom_pages_note',
              "Dashboard and My Assignments are always included. Superadmin pages can't be given to a custom user."),
          style: TextStyle(fontSize: 11, color: subColor),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton(
              onPressed: enabled ? () => copyFrom(settings?.scoutPages ?? defaultScoutPages) : null,
              child: Text(ctx.tr('users.copy_scout_pages', 'Copy Scout pages')),
            ),
            TextButton(
              onPressed: enabled ? () => copyFrom(settings?.analyticsPages ?? defaultAnalyticsPages) : null,
              child: Text(ctx.tr('users.copy_analytics_pages', 'Copy Analytics pages')),
            ),
            TextButton(
              onPressed: enabled ? () => onChanged(locked) : null,
              child: Text(ctx.tr('users.clear_pages', 'Clear')),
            ),
          ],
        ),
        Wrap(
          spacing: 4,
          children: [
            for (final page in customRoleGrantablePages)
              SizedBox(
                width: 200,
                child: CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  visualDensity: VisualDensity.compact,
                  title: Text(page.value, style: const TextStyle(fontSize: 13)),
                  value: selected.contains(page.key),
                  onChanged: enabled && grantable.contains(page.key)
                      ? (checked) {
                          final next = List<String>.from(selected)..remove(page.key);
                          if (checked == true) next.add(page.key);
                          onChanged(next);
                        }
                      : null,
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// Makes a one-time code that lets someone sign up themselves, with a role picked here, and shows it.
  Future<void> _createAdminCode() async {
    final caller = widget.apiService.currentUser;
    final choice = await showDialog<({String role, int team, String program})>(
      context: context,
      builder: (_) => _SignUpCodeDialog(
        team: caller?.teamNumber,
        program: caller?.program ?? widget.apiService.currentProgram,
        canPickTeam: _isSuperAdmin,
      ),
    );
    if (choice == null || !mounted) return;
    final (:role, :team, :program) = choice;
    final result = await widget.apiService.createAdminApprovalCode(teamNumber: team, program: program, role: role);
    if (!mounted) return;
    final code = result.data;
    if (!result.success || code == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message ?? context.tr('users.admin_code_failed', "The code couldn't be created. Try again.")),
          backgroundColor: ObsidianUITheme.errorRed,
        ),
      );
      return;
    }
    await _showCode(
      code,
      title: context.tr('users.admin_code_for', '{role} code for {program} team {team}:').replaceAll('{role}', _SignUpCodeDialog.roleLabel(context, role)).replaceAll('{program}', program).replaceAll('{team}', '$team'),
      note: _signUpCodeNote,
    );
  }

  /// Makes a one-time code for someone who was blocked by the age check by mistake, and shows it.
  Future<void> _createReactivationCode() async {
    final result = await widget.apiService.createReactivationCode();
    if (!mounted) return;
    final code = result.data;
    if (!result.success || code == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message ?? context.tr('users.admin_code_failed', "The code couldn't be created. Try again.")),
          backgroundColor: ObsidianUITheme.errorRed,
        ),
      );
      return;
    }
    await _showCode(
      code,
      title: context.tr('users.age_code_label', 'Reactivation code:'),
      note: _reactivationCodeNote,
    );
  }

  Future<void> _showCode(String code, {required String title, required String note}) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(code, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Text(note),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: code)),
            child: Text(MaterialLocalizations.of(ctx).copyButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(MaterialLocalizations.of(ctx).closeButtonLabel),
          ),
        ],
      ),
    );
  }

  /// One-time codes: letting someone sign up, and for superadmins lifting an age block.
  Widget _buildCodesCard() {
    final textColor = ObsidianUITheme.getPrimaryTextColor(context);
    final noteStyle = TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context));
    List<Widget> section(String title, String note, String action, IconData icon, VoidCallback onPressed) => [
          Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor)),
          const SizedBox(height: 4),
          Text(note, style: noteStyle),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(action)),
          ),
        ];
    return ObsidianGlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...section(
              context.tr('users.admin_code_title', 'Let someone sign up'),
              _signUpCodeNote,
              context.tr('users.admin_code_create', 'Create approval code'),
              Icons.key_outlined,
              _createAdminCode,
            ),
            if (_isSuperAdmin) ...[
              const SizedBox(height: 20),
              ...section(
                context.tr('users.age_code_title', 'Reactivate someone blocked by the age check'),
                _reactivationCodeNote,
                context.tr('users.age_code_create', 'Create reactivation code'),
                Icons.lock_open_outlined,
                _createReactivationCode,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String get _signUpCodeNote => context.tr(
        'users.admin_code_note',
        'Anyone joining a team that has an admin needs a code to create their own account. Each code works for one person and one role, for 24 hours. Only give codes to people you know. Be extra careful with admin codes: admins can see and change everything on your team.',
      );

  String get _reactivationCodeNote => context.tr(
        'users.age_code_note',
        "Anyone whose birth date makes them under 13 is blocked on that device for 24 hours. If they entered it by mistake, send them a code to enter there. Each code works once, for 24 hours. Only give one to someone you've confirmed is 13 or older.",
      );

  Widget _buildCreateUserButton() {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: ObsidianUITheme.primaryAccent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        icon: _isCreatingUser
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : const Icon(Icons.person_add_rounded, color: Colors.white, size: 18),
        label: Text(
          context.tr('users.create_user', 'Create user'),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        onPressed: _isCreatingUser ? null : _handleCreateUser,
      ),
    );
  }

  Widget _buildFilterBar(bool isDesktop) {
    return ObsidianGlassCard(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.filter_list_rounded, size: 18, color: ObsidianUITheme.primaryAccent),
                const SizedBox(width: 8),
                Text(
                  context.tr('users.current_users', 'Current users'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: ObsidianUITheme.getPrimaryTextColor(context),
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.restart_alt_rounded, size: 16),
                  label: Text(context.tr('users.reset', 'Reset')),
                  onPressed: _resetFilters,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (isDesktop)
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Username Search
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _searchController,
                      onChanged: _onSearchChanged,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: context.tr('users.search_username', 'Search Username'),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: _searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                onPressed: () {
                                  _searchController.clear();
                                  _onSearchChanged('');
                                },
                              )
                            : null,
                      ),
                    ),
                  ),

                  // Team Filter (SuperAdmin only)
                  if (_isSuperAdmin)
                    SizedBox(
                      width: 140,
                      child: TextField(
                        controller: _teamFilterController,
                        keyboardType: TextInputType.number,
                        onChanged: _onTeamFilterChanged,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: context.tr('users.filter_team', 'Filter Team'),
                          prefixIcon: const Icon(Icons.tag_rounded, size: 18),
                        ),
                      ),
                    ),

                  // Program Filter (SuperAdmin only)
                  if (_isSuperAdmin)
                    SizedBox(
                      width: 150,
                      child: DropdownButtonFormField<String>(
                        initialValue: _programFilter,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          prefixIcon: Icon(Icons.category_rounded, size: 18),
                        ),
                        dropdownColor: ObsidianUITheme.getSurfaceColor(context),
                        items: const [
                          DropdownMenuItem(value: '', child: Text('All Programs')),
                          DropdownMenuItem(value: 'FRC', child: Text('FRC')),
                          DropdownMenuItem(value: 'FTC', child: Text('FTC')),
                        ],
                        onChanged: (val) {
                          setState(() => _programFilter = val ?? '');
                          _loadUsers(append: false);
                        },
                      ),
                    ),

                  // Role Filter
                  SizedBox(
                    width: 180,
                    child: DropdownButtonFormField<String>(
                      initialValue: _roleFilter,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.badge_rounded, size: 18),
                      ),
                      dropdownColor: ObsidianUITheme.getSurfaceColor(context),
                      items: [
                        DropdownMenuItem(value: '', child: Text(context.tr('users.all_roles', 'All Roles'))),
                        const DropdownMenuItem(value: 'SCOUT', child: Text('Scout')),
                        const DropdownMenuItem(value: 'ANALYTICS', child: Text('Analytics')),
                        DropdownMenuItem(value: 'CUSTOM', child: Text(context.tr('users.custom_role', 'Custom'))),
                        DropdownMenuItem(value: 'ADMIN', child: Text(context.tr('index.admin', 'Admin'))),
                        if (_isSuperAdmin)
                          DropdownMenuItem(value: 'SUPERADMIN', child: Text(context.tr('users.super_admin', 'Super Admin'))),
                      ],
                      onChanged: (val) {
                        setState(() => _roleFilter = val ?? '');
                        _loadUsers(append: false);
                      },
                    ),
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Username Search
                  TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: context.tr('users.search_username', 'Search Username'),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              onPressed: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                            )
                          : null,
                    ),
                  ),

                  // Team Filter (SuperAdmin only)
                  if (_isSuperAdmin) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _teamFilterController,
                      keyboardType: TextInputType.number,
                      onChanged: _onTeamFilterChanged,
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: context.tr('users.filter_team', 'Filter Team'),
                        prefixIcon: const Icon(Icons.tag_rounded, size: 18),
                      ),
                    ),
                  ],

                  // Program Filter (SuperAdmin only)
                  if (_isSuperAdmin) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _programFilter,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        isDense: true,
                        prefixIcon: Icon(Icons.category_rounded, size: 18),
                      ),
                      dropdownColor: ObsidianUITheme.getSurfaceColor(context),
                      items: const [
                        DropdownMenuItem(value: '', child: Text('All Programs')),
                        DropdownMenuItem(value: 'FRC', child: Text('FRC')),
                        DropdownMenuItem(value: 'FTC', child: Text('FTC')),
                      ],
                      onChanged: (val) {
                        setState(() => _programFilter = val ?? '');
                        _loadUsers(append: false);
                      },
                    ),
                  ],

                  // Role Filter
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _roleFilter,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(Icons.badge_rounded, size: 18),
                    ),
                    dropdownColor: ObsidianUITheme.getSurfaceColor(context),
                    items: [
                      DropdownMenuItem(value: '', child: Text(context.tr('users.all_roles', 'All Roles'))),
                      const DropdownMenuItem(value: 'SCOUT', child: Text('Scout')),
                      const DropdownMenuItem(value: 'ANALYTICS', child: Text('Analytics')),
                      DropdownMenuItem(value: 'CUSTOM', child: Text(context.tr('users.custom_role', 'Custom'))),
                      DropdownMenuItem(value: 'ADMIN', child: Text(context.tr('index.admin', 'Admin'))),
                      if (_isSuperAdmin)
                        DropdownMenuItem(value: 'SUPERADMIN', child: Text(context.tr('users.super_admin', 'Super Admin'))),
                    ],
                    onChanged: (val) {
                      setState(() => _roleFilter = val ?? '');
                      _loadUsers(append: false);
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopTable() {
    final caller = widget.apiService.currentUser;
    final headerTextColor = ObsidianUITheme.getPrimaryTextColor(context);

    return ObsidianGlassCard(
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(
              ObsidianUITheme.primaryAccent.withValues(alpha: 0.08),
            ),
            columns: [
              DataColumn(
                label: const Text('User'),
                onSort: (_, __) => _toggleSort('username'),
              ),
              DataColumn(
                label: const Text('Email'),
                onSort: (_, __) => _toggleSort('email'),
              ),
              DataColumn(
                label: const Text('Team'),
                onSort: (_, __) => _toggleSort('team'),
              ),
              DataColumn(
                label: const Text('Role'),
                onSort: (_, __) => _toggleSort('role'),
              ),
              DataColumn(
                label: const Text('Created'),
                onSort: (_, __) => _toggleSort('created'),
              ),
              DataColumn(
                label: const Text('Last Login'),
                onSort: (_, __) => _toggleSort('lastLogin'),
              ),
              const DataColumn(label: Text('Actions')),
            ],
            rows: _users.map((user) {
              final canEdit = _isSuperAdmin || (!user.isSuperAdmin && user.teamNumber == caller?.teamNumber && !(_isCustomManager && user.isAdmin));
              final teamDisplay = _isSuperAdmin ? '[${user.program}] ${user.teamNumber}' : '${user.teamNumber}';
              final createdDisplay = _formatDate(user.createdAt);
              final lastLoginDisplay = _formatDate(user.lastLogin) ?? 'Never';

              return DataRow(
                cells: [
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ObsidianUserAvatar(
                          profilePicture: user.profilePicture,
                          username: user.username,
                          size: 32,
                          serverUrl: widget.apiService.serverUrl,
                        ),
                        const SizedBox(width: 10),
                        Text(user.username, style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  DataCell(
                    Text(
                      user.email?.isNotEmpty == true ? user.email! : 'None',
                      style: TextStyle(
                        color: user.email?.isNotEmpty == true ? headerTextColor : ObsidianUITheme.getSecondaryTextColor(context),
                        fontStyle: user.email?.isNotEmpty == true ? FontStyle.normal : FontStyle.italic,
                      ),
                    ),
                  ),
                  DataCell(Text(teamDisplay)),
                  DataCell(_buildRoleBadge(user.role, customPageCount: user.customPages.length)),
                  DataCell(Text(createdDisplay ?? '—')),
                  DataCell(Text(lastLoginDisplay)),
                  DataCell(
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (canEdit) ...[
                          IconButton(
                            icon: Icon(Icons.edit_rounded, size: 18, color: ObsidianUITheme.primaryAccent),
                            tooltip: 'Edit User',
                            onPressed: () => _openEditModal(user),
                          ),
                          IconButton(
                            icon: Icon(Icons.download_rounded, size: 18, color: ObsidianUITheme.primaryAccent),
                            tooltip: context.tr('export.admin_button', 'Export data'),
                            onPressed: () => _exportUser(user),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, size: 18, color: ObsidianUITheme.errorRed),
                            tooltip: 'Delete User',
                            onPressed: () => _handleDeleteUser(user),
                          ),
                        ] else ...[
                          const SizedBox(width: 32),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileList() {
    final caller = widget.apiService.currentUser;

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _users.length,
      itemBuilder: (context, index) {
        final user = _users[index];
        final canEdit = _isSuperAdmin || (!user.isSuperAdmin && user.teamNumber == caller?.teamNumber && !(_isCustomManager && user.isAdmin));
        final teamDisplay = _isSuperAdmin ? '[${user.program}] Team ${user.teamNumber}' : 'Team ${user.teamNumber}';
        final lastLoginDisplay = _formatDate(user.lastLogin) ?? 'Never';

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ObsidianGlassCard(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ObsidianUserAvatar(
                        profilePicture: user.profilePicture,
                        username: user.username,
                        size: 44,
                        serverUrl: widget.apiService.serverUrl,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.username,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: ObsidianUITheme.getPrimaryTextColor(context),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              user.email?.isNotEmpty == true ? user.email! : 'No email configured',
                              style: TextStyle(
                                fontSize: 12,
                                color: ObsidianUITheme.getSecondaryTextColor(context),
                                fontStyle: user.email?.isNotEmpty == true ? FontStyle.normal : FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildRoleBadge(user.role, customPageCount: user.customPages.length),
                    ],
                  ),
                  const Divider(height: 20),
                  Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 14, color: ObsidianUITheme.getSecondaryTextColor(context)),
                      const SizedBox(width: 4),
                      Text(teamDisplay, style: TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context))),
                      const Spacer(),
                      Icon(Icons.access_time_rounded, size: 14, color: ObsidianUITheme.getSecondaryTextColor(context)),
                      const SizedBox(width: 4),
                      Text('Login: $lastLoginDisplay', style: TextStyle(fontSize: 12, color: ObsidianUITheme.getSecondaryTextColor(context))),
                    ],
                  ),
                  if (canEdit) ...[
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: ObsidianUITheme.primaryAccent,
                            side: BorderSide(color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.4)),
                          ),
                          icon: const Icon(Icons.edit_rounded, size: 14),
                          label: Text(context.tr('users.edit', 'Edit')),
                          onPressed: () => _openEditModal(user),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: ObsidianUITheme.errorRed,
                            side: BorderSide(color: ObsidianUITheme.errorRed.withValues(alpha: 0.4)),
                          ),
                          icon: const Icon(Icons.delete_outline_rounded, size: 14),
                          label: Text(context.tr('users.delete', 'Delete')),
                          onPressed: () => _handleDeleteUser(user),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.download_rounded, size: 18),
                          tooltip: context.tr('export.admin_button', 'Export data'),
                          onPressed: () => _exportUser(user),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRoleBadge(String role, {int customPageCount = 0}) {
    final r = role.toUpperCase();
    Color bg;
    Color fg;
    String label;

    switch (r) {
      case 'SUPERADMIN':
        bg = Colors.purple.withValues(alpha: 0.2);
        fg = Colors.purpleAccent;
        label = 'Site Admin';
        break;
      case 'ADMIN':
        bg = ObsidianUITheme.errorRed.withValues(alpha: 0.2);
        fg = ObsidianUITheme.errorRed;
        label = 'Admin';
        break;
      case 'ANALYTICS':
        bg = ObsidianUITheme.warningOrange.withValues(alpha: 0.2);
        fg = ObsidianUITheme.warningOrange;
        label = 'Analytics';
        break;
      case 'CUSTOM':
        bg = ObsidianUITheme.successGreen.withValues(alpha: 0.2);
        fg = ObsidianUITheme.successGreen;
        label = '${context.tr('users.custom_role', 'Custom')} ($customPageCount ${context.tr('users.pages_count', 'pages')})';
        break;
      case 'SCOUT':
      default:
        bg = Colors.cyan.withValues(alpha: 0.2);
        fg = ObsidianUITheme.defaultPrimaryAccent;
        label = 'Scout';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }

  String? _formatDate(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final dt = DateTime.parse(raw).toLocal();
      final year = dt.year.toString();
      final month = dt.month.toString().padLeft(2, '0');
      final day = dt.day.toString().padLeft(2, '0');
      final hour = dt.hour.toString().padLeft(2, '0');
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$year-$month-$day $hour:$minute';
    } catch (_) {
      return raw;
    }
  }
}

/// Picks the role for a sign-up code, and for superadmins the team and program too.
class _SignUpCodeDialog extends StatefulWidget {
  final int? team;
  final String program;
  final bool canPickTeam;

  const _SignUpCodeDialog({required this.team, required this.program, required this.canPickTeam});

  static String roleLabel(BuildContext context, String role) => switch (role) {
        'ADMIN' => context.tr('config.self_register_role_admin', 'Admin'),
        'ANALYTICS' => context.tr('config.self_register_role_analytics', 'Analytics'),
        _ => context.tr('config.self_register_role_scout', 'Scout'),
      };

  @override
  State<_SignUpCodeDialog> createState() => _SignUpCodeDialogState();
}

class _SignUpCodeDialogState extends State<_SignUpCodeDialog> {
  final _team = TextEditingController();
  late String _program = widget.program.toUpperCase() == 'FTC' ? 'FTC' : 'FRC';
  String _role = 'SCOUT';
  bool _teamMissing = false;

  @override
  void dispose() {
    _team.dispose();
    super.dispose();
  }

  void _submit() {
    final team = widget.canPickTeam ? int.tryParse(_team.text.trim()) : widget.team;
    if (team == null || team <= 0) {
      setState(() => _teamMissing = true);
      return;
    }
    Navigator.of(context).pop((role: _role, team: team, program: _program));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(context.tr('users.admin_code_title', 'Let someone sign up')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.canPickTeam) ...[
            TextField(
              key: const Key('code-team'),
              controller: _team,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: context.tr('login.team_number', 'Team Number'),
                errorText: _teamMissing ? context.tr('users.code_team_missing', 'Enter a valid team number') : null,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: const Key('code-program'),
              initialValue: _program,
              decoration: InputDecoration(labelText: context.tr('login.program', 'Program')),
              items: [for (final program in ['FRC', 'FTC']) DropdownMenuItem(value: program, child: Text(program))],
              onChanged: (value) => _program = value ?? _program,
            ),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<String>(
            key: const Key('code-role'),
            initialValue: _role,
            isExpanded: true,
            decoration: InputDecoration(labelText: context.tr('users.admin_code_role', 'Role for the new account')),
            items: [
              for (final role in ['SCOUT', 'ANALYTICS', 'ADMIN'])
                DropdownMenuItem(value: role, child: Text(_SignUpCodeDialog.roleLabel(context, role))),
            ],
            onChanged: (value) => _role = value ?? _role,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.tr('common.cancel', 'Cancel'))),
        FilledButton(onPressed: _submit, child: Text(context.tr('users.admin_code_create', 'Create approval code'))),
      ],
    );
  }
}
