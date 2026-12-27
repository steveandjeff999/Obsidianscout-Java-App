import 'package:flutter/material.dart';
import '../theme/obsidian_tokens.dart';
import 'package:flutter/services.dart';
import '../l10n/app_localizations.dart';
import '../theme/obsidian_ui_theme.dart';
import 'guest_link_screen.dart';
import '../widgets/obsidian_glass_card.dart';
import '../widgets/reset_password_modal.dart';
import '../widgets/age_block.dart';
import '../widgets/terms_gate.dart';
import '../services/age_check.dart';
import '../services/account_manager_service.dart';
import '../services/api_service.dart';
import '../services/auth_storage_service.dart';
import '../services/biometric_auth_service.dart';
import '../services/guest_service.dart';
import '../models/account_rules.dart';
import '../models/api_response.dart';

class LoginScreen extends StatefulWidget {
  final ApiService apiService;
  final VoidCallback onLoginSuccess;
  /// Signing in to another account while one stays signed in: shows a back button,
  /// skips the biometric lock and prompts, and [onCancel] returns to the current account.
  final bool addAccountMode;
  final VoidCallback? onCancel;
  /// A saved account whose session ended, to sign back in to.
  final SavedAccount? prefillAccount;
  final bool forcePasswordEntry;
  final GuestService? guestService;

  const LoginScreen({
    super.key,
    required this.apiService,
    required this.onLoginSuccess,
    this.addAccountMode = false,
    this.onCancel,
    this.prefillAccount,
    this.forcePasswordEntry = false,
    this.guestService,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _loginFormKey = GlobalKey<FormState>();
  final _registerFormKey = GlobalKey<FormState>();
  final _forgotFormKey = GlobalKey<FormState>();

  late TextEditingController _serverUrlController;
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _teamNumberController = TextEditingController();

  // Register Controllers
  final TextEditingController _regUsernameController = TextEditingController();
  final TextEditingController _regEmailController = TextEditingController();
  final TextEditingController _regTeamNumberController = TextEditingController();
  final TextEditingController _regPasswordController = TextEditingController();
  final TextEditingController _regConfirmPasswordController = TextEditingController();

  // Forgot Password Controllers
  final TextEditingController _forgotEmailController = TextEditingController();
  final TextEditingController _forgotUsernameController = TextEditingController();
  final TextEditingController _forgotTeamNumberController = TextEditingController();

  String _selectedProgram = 'FRC';
  String _regProgram = 'FRC';
  String _regRole = 'SCOUT';
  bool _keepMeLoggedIn = true;
  bool _regKeepMeLoggedIn = true;

  final TextEditingController _regBirthDateController = TextEditingController();
  /// Servers can turn FTC off. Picking it then greys out the rest of the form and says why; the server refuses it too.
  bool _ftcOffered = true;
  /// Superadmins keep access on any team, so they can turn FTC back on.
  bool _ftcSuperadmin = false;
  bool _regAgeBlocked = false;
  bool _regAgreed = false;
  final TextEditingController _regAdminCodeController = TextEditingController();

  bool _isSubmitting = false;
  bool _isSendingForgot = false;
  bool _showServerConfig = false;
  int _activeTabIndex = 0; // 0 = Sign In, 1 = Create Account, 2 = Recover Password
  int _forgotTabIndex = 0; // 0 = Email, 1 = Username & Team
  DateTime? _lastBackPressTime;

  // Biometric / Passkey State
  bool _isBiometricAvailable = false;
  bool _isBiometricEnrolled = false;
  bool _isLocked = false;
  bool _isAuthenticatingBiometric = false;

  /// Scouting with a guest link, for people without an account.
  late final GuestService _guest = widget.guestService ?? GuestService();

  @override
  void initState() {
    super.initState();
    final prefill = widget.prefillAccount;
    _serverUrlController = TextEditingController(text: prefill?.serverUrl ?? widget.apiService.serverUrl)..addListener(_serverUrlEdited);
    if (widget.addAccountMode) {
      _keepMeLoggedIn = true;
      _regKeepMeLoggedIn = true;
      if (prefill != null) {
        _usernameController.text = prefill.username;
        if (prefill.teamNumber > 0) _teamNumberController.text = prefill.teamNumber.toString();
        _selectedProgram = prefill.program;
        if (_selectedProgram == 'FTC') _checkFtc();
      }
      // Biometric sign-in is tied to one account, so it is not offered here.
      return;
    }
    _keepMeLoggedIn = widget.apiService.keepMeLoggedIn;
    _regKeepMeLoggedIn = widget.apiService.keepMeLoggedIn;
    if (widget.apiService.savedUsername.isNotEmpty) {
      _usernameController.text = widget.apiService.savedUsername;
    }
    _initBiometrics();
    // Shows "Continue guest scouting" when a link is still open here.
    _guest.restore().then((open) {
      if (open && mounted) setState(() {});
    });
  }

  Future<void> _openGuest() async {
    await openGuestScouting(context, _guest);
    if (mounted) setState(() {});
  }

  Future<void> _initBiometrics() async {
    if (widget.forcePasswordEntry) return;
    final available = await BiometricAuthService.isAvailable();
    if (!available) return;

    final enrolled = await AuthStorageService.isEnrolled();
    final requireOnLaunch = await AuthStorageService.isRequireOnLaunch();

    if (mounted) {
      setState(() {
        _isBiometricAvailable = available;
        _isBiometricEnrolled = enrolled;
        if (enrolled && requireOnLaunch) {
          _isLocked = true;
        }
      });

      if (enrolled && requireOnLaunch) {
        _handleBiometricUnlock();
      }
    }
  }

  Future<void> _handleBiometricUnlock() async {
    if (_isAuthenticatingBiometric) return;
    setState(() => _isAuthenticatingBiometric = true);

    try {
      final authenticated = await BiometricAuthService.authenticate(
        reason: 'Unlock ObsidianScout with your passkey or biometrics',
      );
      if (authenticated) {
        if (!mounted) return;
        setState(() => _isSubmitting = true);
        final success = await widget.apiService.silentLogin();
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        if (success) {
          widget.onLoginSuccess();
          return;
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to authenticate with server. Please check your connection.'),
              backgroundColor: ObsidianUITheme.errorRed,
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isAuthenticatingBiometric = false);
      }
    }
  }

  Future<bool?> _showEnrollBiometricDialog() {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final surface = ObsidianUITheme.getSurfaceColor(ctx);
        final primaryText = ObsidianUITheme.getPrimaryTextColor(ctx);
        final secondaryText = ObsidianUITheme.getSecondaryTextColor(ctx);
        return AlertDialog(
          backgroundColor: surface,
          title: Row(
            children: [
              Icon(Icons.fingerprint_rounded, color: ObsidianUITheme.primaryAccent),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Enable Biometric Sign-In?', style: TextStyle(color: primaryText, fontSize: 18)),
              ),
            ],
          ),
          content: Text(
            'Would you like to use device biometrics (Fingerprint, Face, or Windows Hello) to sign in securely and quickly next time?',
            style: TextStyle(color: secondaryText, fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Not Now', style: TextStyle(color: secondaryText)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: ObsidianUITheme.primaryAccent,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Enable', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _serverUrlController.dispose();
    _regBirthDateController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _teamNumberController.dispose();
    _regUsernameController.dispose();
    _regEmailController.dispose();
    _regAdminCodeController.dispose();
    _regTeamNumberController.dispose();
    _regPasswordController.dispose();
    _regConfirmPasswordController.dispose();
    _forgotEmailController.dispose();
    _forgotUsernameController.dispose();
    _forgotTeamNumberController.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    if (!_loginFormKey.currentState!.validate()) return;
    _loginFormKey.currentState!.save();

    setState(() => _isSubmitting = true);

    await widget.apiService.setServerUrl(_serverUrlController.text.trim());

    final username = _usernameController.text.trim();
    // Passwords are sent exactly as typed (registration does not trim them either).
    final password = _passwordController.text;
    final teamNum = int.tryParse(_teamNumberController.text.trim()) ?? 0;

    final success = await widget.apiService.login(
      username,
      password,
      teamNumber: teamNum,
      program: _selectedProgram,
      keepMeLoggedIn: _keepMeLoggedIn,
    );

    if (mounted) setState(() => _isSubmitting = false);

    if (mounted) {
      if (success && widget.addAccountMode) {
        widget.onLoginSuccess();
      } else if (success) {
        final isAvailable = await BiometricAuthService.isAvailable();
        final isEnrolled = await AuthStorageService.isEnrolled();
        final isDismissed = await AuthStorageService.isPromptDismissed();

        if (mounted) {
          setState(() {
            _isBiometricEnrolled = isEnrolled;
          });
        }

        if (isAvailable && isEnrolled) {
          // If still enrolled (same account), keep stored credentials fresh
          await widget.apiService.enrollBiometric(
            username: username,
            password: password,
            teamNumber: teamNum,
            program: _selectedProgram,
          );
        } else if (isAvailable && !isEnrolled && !isDismissed) {
          final shouldEnroll = await _showEnrollBiometricDialog();
          if (shouldEnroll == true) {
            final authenticated = await BiometricAuthService.authenticate(
              reason: 'Scan biometric to complete enrollment',
            );
            if (authenticated) {
              await widget.apiService.enrollBiometric(
                username: username,
                password: password,
                teamNumber: teamNum,
                program: _selectedProgram,
              );
            }
          } else {
            // User selected 'Not Now' or dismissed dialog -> never ask again
            await AuthStorageService.setPromptDismissed(true);
          }
        }
        widget.onLoginSuccess();
      } else {
        // Prefer the server's reason (e.g. rate limiting) when there is one.
        final serverMessage = widget.apiService.lastLoginError;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(serverMessage ?? 'Login failed. Please check your credentials and server connection.'),
            backgroundColor: ObsidianUITheme.errorRed,
          ),
        );
      }
    }
  }

  bool get _ftcOff =>
      !_ftcOffered && (_activeTabIndex == 0 ? _selectedProgram == 'FTC' && !_ftcSuperadmin : _activeTabIndex == 1 && _regProgram == 'FTC');

  Future<void> _checkFtc() async {
    final url = _serverUrlController.text.trim();
    final offered = await widget.apiService.isFtcOffered(serverUrl: url);
    if (mounted && url == _serverUrlController.text.trim()) setState(() => _ftcOffered = offered);
  }

  /// The answer belongs to the server it came from.
  void _serverUrlEdited() {
    if (!_ftcOffered) setState(() => _ftcOffered = true);
  }

  /// [children] with everything but the program list greyed out, and the notice under it, while FTC is off here.
  List<Widget> _withFtcNotice(List<Widget> children) => [
        for (final child in children)
          if (child is DropdownButtonFormField<String> && child.key == _programKey) ...[
            child,
            if (_ftcOff) _buildFtcOffNotice(),
          ] else
            _greyWhenFtcOff(child),
      ];

  static const _programKey = Key('auth-program');

  Widget _greyWhenFtcOff(Widget child) => ExcludeFocus(
        excluding: _ftcOff,
        child: IgnorePointer(ignoring: _ftcOff, child: Opacity(opacity: _ftcOff ? 0.4 : 1, child: child)),
      );

  Widget _buildFtcOffNotice() => Container(
        key: const Key('ftc-off-notice'),
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: ObsidianUITheme.warningOrange.withValues(alpha: 0.1),
          border: Border.all(color: ObsidianUITheme.warningOrange),
          borderRadius: BorderRadius.circular(ObsidianTokens.radius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(
                'login.ftc_off',
                "FTC scouting isn't offered on this server at this time. You can still use ObsidianScout for FTC by hosting your own copy.",
              ),
              style: TextStyle(color: ObsidianUITheme.getPrimaryTextColor(context)),
            ),
            Wrap(
              children: [
                TextButton(
                  onPressed: () => openLegalPage('https://github.com/steveandjeff999', 'Obsidianscout-Java'),
                  child: Text(context.tr('login.ftc_off_self_host', 'How to host your own')),
                ),
                if (_activeTabIndex == 0)
                  TextButton(
                    onPressed: () => setState(() => _ftcSuperadmin = true),
                    child: Text(context.tr('login.ftc_off_superadmin', 'Superadmin sign-in')),
                  ),
              ],
            ),
          ],
        ),
      );

  void _handleRegister() async {
    if (!_registerFormKey.currentState!.validate()) return;
    _registerFormKey.currentState!.save();

    if (_regPasswordController.text != _regConfirmPasswordController.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Passwords do not match'),
          backgroundColor: ObsidianUITheme.warningOrange,
        ),
      );
      return;
    }

    final teamNum = int.tryParse(_regTeamNumberController.text.trim());
    if (teamNum == null || teamNum <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a valid positive team number'),
          backgroundColor: ObsidianUITheme.warningOrange,
        ),
      );
      return;
    }

    final birthDate = AgeCheck.parse(_regBirthDateController.text);
    if (birthDate == null) return;
    // Nothing else on the form is sent until this has passed.
    setState(() => _isSubmitting = true);
    final serverUrl = _serverUrlController.text.trim();
    final oldEnough = await AgeCheck.passes(AgeCheck.signup, birthDate, (date) => widget.apiService.checkBirthDate(date, serverUrl: serverUrl));
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _regAgeBlocked = oldEnough == false;
    });
    if (oldEnough == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('terms.accept_failed', "That didn't save. Check your connection and try again.")),
          backgroundColor: ObsidianUITheme.errorRed,
        ),
      );
    }
    if (oldEnough != true) return;
    if (!_regAgreed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.tr('register.terms_required', 'Please agree to the Terms of Service and Privacy Policy')),
          backgroundColor: ObsidianUITheme.warningOrange,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    await widget.apiService.setServerUrl(_serverUrlController.text.trim());

    final response = await widget.apiService.register(
      _regUsernameController.text.trim(),
      _regPasswordController.text,
      teamNumber: teamNum,
      program: _regProgram,
      email: _regEmailController.text.trim(),
      role: _regRole,
      keepMeLoggedIn: _regKeepMeLoggedIn,
      adminApprovalCode: _regAdminCodeController.text.trim(),
      birthDate: birthDate,
    );

    if (mounted) setState(() => _isSubmitting = false);

    if (mounted) {
      if (response.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('dashboard.sync_complete')),
            backgroundColor: ObsidianUITheme.successGreen,
          ),
        );
        widget.onLoginSuccess();
      } else {
        final isRegistrationLocked = response.statusCode == 403 ||
            response.errorCode == 'REGISTRATION_LOCKED' ||
            (response.message != null &&
                (response.message!.toLowerCase().contains('registration is locked') ||
                 response.message!.toLowerCase().contains('registration_locked') ||
                 response.message!.toLowerCase().contains('locked')));

        final String errorMsg;
        if (isRegistrationLocked) {
          errorMsg = context.tr(
            'login.registration_locked',
            'Registration is locked for that team',
          );
        } else if (response.message != null && response.message!.trim().isNotEmpty) {
          errorMsg = response.message!;
        } else {
          errorMsg = 'Registration failed. Please check your information and try again.';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: ObsidianUITheme.errorRed,
            // The team has an admin, but this person may not be able to reach them.
            duration: Duration(seconds: response.errorCode == 'ADMIN_APPROVAL_NEEDED' ? 12 : 4),
            action: response.errorCode == 'ADMIN_APPROVAL_NEEDED'
                ? SnackBarAction(
                    label: context.tr('login.contact_us', 'Contact Us'),
                    textColor: Colors.white,
                    onPressed: () => openLegalPage(_serverUrlController.text, 'contact'),
                  )
                : null,
          ),
        );
      }
    }
  }

  void _handleForgotPassword() async {
    if (!_forgotFormKey.currentState!.validate()) return;
    _forgotFormKey.currentState!.save();

    setState(() => _isSendingForgot = true);

    await widget.apiService.setServerUrl(_serverUrlController.text.trim());

    final ApiResponse<Map<String, dynamic>> response;
    if (_forgotTabIndex == 0) {
      response = await widget.apiService.forgotPassword(
        email: _forgotEmailController.text.trim(),
        isApp: true,
      );
    } else {
      final teamNum = int.tryParse(_forgotTeamNumberController.text.trim()) ?? 0;
      response = await widget.apiService.forgotPassword(
        username: _forgotUsernameController.text.trim(),
        teamNumber: teamNum,
        isApp: true,
      );
    }

    if (mounted) setState(() => _isSendingForgot = false);

    if (mounted) {
      if (response.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(response.message ?? 'Password reset token sent to registered email.'),
            backgroundColor: ObsidianUITheme.successGreen,
          ),
        );
        _openResetPasswordModal();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(response.message ?? 'Failed to request password reset.'),
            backgroundColor: ObsidianUITheme.errorRed,
          ),
        );
      }
    }
  }

  void _openResetPasswordModal([String? token]) {
    ResetPasswordModal.show(
      context,
      apiService: widget.apiService,
      initialToken: token,
      onResetSuccess: (updatedUsername) {
        setState(() {
          _usernameController.text = updatedUsername;
          _activeTabIndex = 0;
        });
      },
    );
  }

  void _handleBackPress() {
    if (widget.addAccountMode && widget.onCancel != null) {
      widget.onCancel!();
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressTime == null || now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
      _lastBackPressTime = now;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          backgroundColor: ObsidianUITheme.getSurfaceColor(context),
          content: Row(
            children: [
              const Icon(Icons.arrow_back_rounded, color: ObsidianUITheme.defaultPrimaryAccent, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.tr('app.press_back_again_to_exit'),
                  style: TextStyle(
                    color: ObsidianUITheme.getPrimaryTextColor(context),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryTextColor = ObsidianUITheme.getPrimaryTextColor(context);
    final secondaryTextColor = ObsidianUITheme.getSecondaryTextColor(context);
    final faintTextColor = ObsidianUITheme.getFaintTextColor(context);
    final borderColor = ObsidianUITheme.getBorderColor(context);
    final surfaceColor = ObsidianUITheme.getSurfaceColor(context);

    if (_isLocked) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          _handleBackPress();
        },
        child: Scaffold(
          body: Container(
            decoration: ObsidianUITheme.getBackgroundDecoration(context),
            child: SafeArea(child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24.0),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          'assets/images/obsidian-512.png',
                          width: 80.0,
                          height: 80.0,
                          cacheWidth: 160,
                          cacheHeight: 160,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => Icon(
                            Icons.shield_outlined,
                            size: 80.0,
                            color: ObsidianUITheme.primaryAccent,
                          ),
                        ),
                        const SizedBox(height: 16.0),
                        Text(
                          context.tr('app.title'),
                          style: ObsidianTokens.serif(
                            base: TextStyle(color: primaryTextColor),
                            size: 32.0,
                            weight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8.0),
                        Text(
                          'ObsidianScout is Locked',
                          style: TextStyle(fontSize: 16.0, fontWeight: FontWeight.w600, color: secondaryTextColor),
                        ),
                        const SizedBox(height: 32.0),
                        ObsidianGlassCard(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24.0, horizontal: 16.0),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(16.0),
                                  decoration: BoxDecoration(
                                    color: ObsidianUITheme.primaryAccent.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.fingerprint_rounded,
                                    size: 48.0,
                                    color: ObsidianUITheme.primaryAccent,
                                  ),
                                ),
                                const SizedBox(height: 16.0),
                                Text(
                                  'Passkey Authentication Required',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 16.0,
                                    fontWeight: FontWeight.bold,
                                    color: primaryTextColor,
                                  ),
                                ),
                                const SizedBox(height: 8.0),
                                Text(
                                  'Scan your biometric or passkey to unlock the application.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13.0,
                                    color: secondaryTextColor,
                                  ),
                                ),
                                const SizedBox(height: 24.0),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: ObsidianUITheme.primaryAccent,
                                      padding: const EdgeInsets.symmetric(vertical: 14.0),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12.0),
                                      ),
                                    ),
                                    onPressed: (_isSubmitting || _isAuthenticatingBiometric)
                                        ? null
                                        : _handleBiometricUnlock,
                                    icon: (_isSubmitting || _isAuthenticatingBiometric)
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(Icons.lock_open_rounded, color: Colors.white),
                                    label: Text(
                                      (_isSubmitting || _isAuthenticatingBiometric)
                                          ? 'Unlocking...'
                                          : 'Unlock with Passkey',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15.0,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12.0),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: borderColor),
                                      padding: const EdgeInsets.symmetric(vertical: 14.0),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12.0),
                                      ),
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _isLocked = false;
                                      });
                                    },
                                    icon: Icon(Icons.password_rounded, color: primaryTextColor),
                                    label: Text(
                                      'Use Password Instead',
                                      style: TextStyle(
                                        color: primaryTextColor,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14.0,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )),
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackPress();
      },
      child: Scaffold(
      body: Container(
        decoration: ObsidianUITheme.getBackgroundDecoration(context),
        child: SafeArea(child: Center(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            padding: const EdgeInsets.all(20.0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (widget.addAccountMode) ...[
                          TextButton.icon(
                            onPressed: _isSubmitting ? null : widget.onCancel,
                            icon: Icon(Icons.arrow_back_rounded, color: primaryTextColor, size: 20.0),
                            label: Text(
                              context.tr('accounts.back', 'Back'),
                              style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const Spacer(),
                        ],
                        DropdownButton<String>(
                          value: widget.apiService.currentLocale.languageCode,
                          dropdownColor: surfaceColor,
                          style: TextStyle(color: primaryTextColor, fontWeight: FontWeight.bold),
                          underline: Container(height: 1, color: ObsidianUITheme.primaryAccent),
                          items: const [
                            DropdownMenuItem(value: 'en', child: Text('English 🇺🇸')),
                            DropdownMenuItem(value: 'es', child: Text('Español 🇪🇸')),
                            DropdownMenuItem(value: 'he', child: Text('עברית 🇮🇱')),
                            DropdownMenuItem(value: 'tr', child: Text('Türkçe 🇹🇷')),
                          ],
                          onChanged: (newLang) {
                            if (newLang != null) {
                              widget.apiService.setLocale(Locale(newLang));
                            }
                          },
                        ),
                      ],
                    ),
                    Image.asset(
                      'assets/images/obsidian-512.png',
                      width: 64.0,
                      height: 64.0,
                      cacheWidth: 128,
                      cacheHeight: 128,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => Icon(
                        Icons.shield_outlined,
                        size: 64.0,
                        color: ObsidianUITheme.primaryAccent,
                      ),
                    ),
                    const SizedBox(height: 12.0),
                    Text(
                      context.tr('app.title'),
                      style: ObsidianTokens.serif(
                        base: TextStyle(color: primaryTextColor),
                        size: 32.0,
                        weight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      widget.addAccountMode
                          ? (widget.prefillAccount != null
                              ? context.tr('accounts.sign_back_in', 'Sign back in to {name}')
                                  .replaceAll('{name}', widget.prefillAccount!.username)
                              : context.tr('accounts.add', 'Add another account'))
                          : context.tr('app.subtitle'),
                      style: TextStyle(fontSize: 14.0, color: secondaryTextColor),
                    ),
                    const SizedBox(height: 24.0),

                    // Main Auth Glass Card
                    ObsidianGlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Server URL Configuration Header Toggle
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              context.tr('login.server_config'),
                              style: TextStyle(
                                fontSize: 11.0,
                                fontWeight: FontWeight.bold,
                                color: ObsidianUITheme.primaryAccent,
                                letterSpacing: 0,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              _showServerConfig ? Icons.settings : Icons.settings_outlined,
                              color: _showServerConfig ? ObsidianUITheme.primaryAccent : secondaryTextColor,
                              size: 20.0,
                            ),
                            onPressed: () {
                              setState(() => _showServerConfig = !_showServerConfig);
                            },
                          ),
                        ],
                      ),
                      if (_showServerConfig) ...[
                        const SizedBox(height: 8.0),
                        TextFormField(
                          controller: _serverUrlController,
                          style: TextStyle(color: primaryTextColor, fontSize: 14.0),
                          decoration: InputDecoration(
                            labelText: context.tr('login.server_url'),
                            labelStyle: TextStyle(color: secondaryTextColor),
                            hintText: 'http(s)://your-ip-or-domain(:port)',
                            hintStyle: TextStyle(color: faintTextColor),
                            prefixIcon: Icon(Icons.dns_rounded, color: ObsidianUITheme.primaryAccent),
                            enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
                          ),
                        ),
                        const SizedBox(height: 12.0),
                      ],
                      Divider(color: borderColor),
                      const SizedBox(height: 12.0),

                      // Auth Tab Selector (Sign In vs Create Account) - Hidden in Recovery Mode
                      if (_activeTabIndex != 2) ...[
                        Container(
                          decoration: BoxDecoration(
                            color: borderColor,
                            borderRadius: BorderRadius.circular(16.0),
                            border: Border.all(color: borderColor),
                          ),
                          padding: const EdgeInsets.all(4.0),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _activeTabIndex = 0),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(vertical: 10.0),
                                    decoration: BoxDecoration(
                                      color: _activeTabIndex == 0 ? ObsidianUITheme.primaryAccent : Colors.transparent,
                                      borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                                    ),
                                    child: Text(
                                      context.tr('login.sign_in', 'Sign In'),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.0,
                                        color: _activeTabIndex == 0 ? Colors.white : secondaryTextColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _activeTabIndex = 1),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(vertical: 10.0),
                                    decoration: BoxDecoration(
                                      color: _activeTabIndex == 1 ? ObsidianUITheme.secondaryAccent : Colors.transparent,
                                      borderRadius: BorderRadius.circular(ObsidianTokens.radius),
                                    ),
                                    child: Text(
                                      context.tr('login.create_account', 'Create Account'),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.0,
                                        color: _activeTabIndex == 1 ? Colors.white : secondaryTextColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16.0),
                      ],

                      // Render Login Form, Register Form, or Recover Password Form
                      if (_activeTabIndex == 0)
                        _buildLoginForm(primaryTextColor, secondaryTextColor, borderColor, surfaceColor)
                      else if (_activeTabIndex == 1)
                        _buildRegisterForm(primaryTextColor, secondaryTextColor, borderColor, surfaceColor)
                      else
                        _buildRecoverForm(primaryTextColor, secondaryTextColor, borderColor, surfaceColor),
                    ],
                  ),
                ),
                if (_activeTabIndex != 2) ...[
                  const SizedBox(height: 16.0),

                  // Submit Button Card
                  Opacity(
                    opacity: _ftcOff ? 0.4 : 1,
                    child: ObsidianGlassCard(
                    onTap: _isSubmitting || _ftcOff ? null : (_activeTabIndex == 0 ? _handleLogin : _handleRegister),
                    child: Center(
                      child: _isSubmitting
                          ? CircularProgressIndicator(color: ObsidianUITheme.primaryAccent)
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  _activeTabIndex == 0 ? Icons.login_rounded : Icons.person_add_rounded,
                                  color: primaryTextColor,
                                ),
                                const SizedBox(width: 10.0),
                                Text(
                                  _activeTabIndex == 0 ? context.tr('login.connect_login', 'Sign In') : context.tr('login.create_register', 'Create Account'),
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.0, color: primaryTextColor),
                                ),
                              ],
                            ),
                    ),
                    ),
                  ),
                  if (_activeTabIndex == 0 && _isBiometricAvailable && _isBiometricEnrolled) ...[
                    const SizedBox(height: 12.0),
                    ObsidianGlassCard(
                      onTap: (_isSubmitting || _isAuthenticatingBiometric) ? null : _handleBiometricUnlock,
                      child: Center(
                        child: _isAuthenticatingBiometric
                            ? CircularProgressIndicator(color: ObsidianUITheme.primaryAccent)
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.fingerprint_rounded, color: ObsidianUITheme.defaultPrimaryAccent),
                                  const SizedBox(width: 10.0),
                                  Text(
                                    'Sign In with Passkey / Biometrics',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.0, color: primaryTextColor),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ],
                ],
                if (!widget.addAccountMode) ...[
                  const SizedBox(height: 8.0),
                  TextButton.icon(
                    key: const Key('guest-link-entry'),
                    onPressed: _isSubmitting ? null : _openGuest,
                    icon: const Icon(Icons.link_rounded),
                    label: Text(_guest.isOpen
                        ? context.tr('guest.app_continue', 'Continue guest scouting')
                        : context.tr('guest.app_entry', 'Use a guest link')),
                  ),
                ],
                const SizedBox(height: 8.0),
                LegalLinks(serverUrl: () => _serverUrlController.text),
              ],
            ),
          ),
        ),
      ),
    )),
  ),
),
);
}

  Widget _buildLoginForm(Color primaryTextColor, Color secondaryTextColor, Color borderColor, Color surfaceColor) {
    return Form(
      key: _loginFormKey,
      child: Column(
        children: _withFtcNotice([
          TextFormField(
            controller: _usernameController,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.username', 'Username'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.person_outline, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
            validator: (val) => val == null || val.trim().isEmpty ? context.tr('login.username', 'Username is required') : null,
          ),
          const SizedBox(height: 12.0),
          TextFormField(
            controller: _passwordController,
            obscureText: true,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.password', 'Password'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.lock_outline, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
            validator: (val) => val == null || val.isEmpty ? context.tr('login.password', 'Password is required') : null,
          ),
          const SizedBox(height: 12.0),
          TextFormField(
            controller: _teamNumberController,
            keyboardType: TextInputType.number,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.team_number', 'Team Number'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.group_outlined, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
          ),
          const SizedBox(height: 16.0),
          DropdownButtonFormField<String>(
            key: _programKey,
            isExpanded: true,
            initialValue: _selectedProgram,
            dropdownColor: surfaceColor,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.program', 'Program'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.category_outlined, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
            items: const [
              DropdownMenuItem(
                value: 'FRC',
                child: Text('FRC (FIRST Robotics Competition)', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: 'FTC',
                child: Text('FTC (FIRST Tech Challenge)', overflow: TextOverflow.ellipsis),
              ),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedProgram = val;
                  _ftcSuperadmin = false;
                });
                if (val == 'FTC') _checkFtc();
              }
            },
          ),
          const SizedBox(height: 12.0),
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('login.keep_logged_in', 'Keep me logged in'), style: TextStyle(color: secondaryTextColor, fontSize: 14.0)),
              value: _keepMeLoggedIn,
              activeColor: ObsidianUITheme.primaryAccent,
              onChanged: (val) => setState(() => _keepMeLoggedIn = val ?? true),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() {
                _activeTabIndex = 2;
                _forgotTabIndex = 0;
              }),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                context.tr('index.forgot_usernamepassword', 'Forgot username/password?'),
                style: TextStyle(
                  color: ObsidianUITheme.primaryAccent,
                  fontSize: 13.0,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildRegisterForm(Color primaryTextColor, Color secondaryTextColor, Color borderColor, Color surfaceColor) {
    return Form(
      key: _registerFormKey,
      child: Column(
        children: _withFtcNotice([
          TextFormField(
            controller: _regUsernameController,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.new_username'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.person_add_outlined, color: ObsidianUITheme.secondaryAccent),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
            validator: (val) => AccountRules.validateUsername(val),
          ),
          const SizedBox(height: 12.0),
          TextFormField(
            controller: _regEmailController,
            keyboardType: TextInputType.emailAddress,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.email_optional'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.email_outlined, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
          ),
          const SizedBox(height: 12.0),
          TextFormField(
            controller: _regTeamNumberController,
            keyboardType: TextInputType.number,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.team_number'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.group_outlined, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) return context.tr('login.team_number');
              final n = int.tryParse(val.trim());
              if (n == null || n <= 0) return context.tr('login.team_number');
              return null;
            },
          ),
          const SizedBox(height: 16.0),
          DropdownButtonFormField<String>(
            key: _programKey,
            isExpanded: true,
            initialValue: _regProgram,
            dropdownColor: surfaceColor,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.program'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.category_outlined, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
            items: const [
              DropdownMenuItem(
                value: 'FRC',
                child: Text('FRC (FIRST Robotics Competition)', overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: 'FTC',
                child: Text('FTC (FIRST Tech Challenge)', overflow: TextOverflow.ellipsis),
              ),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() => _regProgram = val);
                if (val == 'FTC') _checkFtc();
              }
            },
          ),
          const SizedBox(height: 12.0),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _regRole,
            dropdownColor: surfaceColor,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.role'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.badge_outlined, color: ObsidianUITheme.secondaryAccent),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
            items: const [
              DropdownMenuItem(value: 'SCOUT', child: Text('Scout', overflow: TextOverflow.ellipsis)),
              DropdownMenuItem(value: 'ANALYTICS', child: Text('Analytics', overflow: TextOverflow.ellipsis)),
              DropdownMenuItem(value: 'ADMIN', child: Text('Admin', overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() => _regRole = val);
              }
            },
          ),
          const SizedBox(height: 12.0),
          TextField(
            key: const Key('register-admin-code'),
            controller: _regAdminCodeController,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('register.admin_code', 'Approval code'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.key_outlined, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
              helperText: context.tr(
                'register.admin_code_note',
                'Needed if the team already has an admin. They can create one on the Users page.',
              ),
              helperMaxLines: 3,
              helperStyle: TextStyle(color: secondaryTextColor),
            ),
          ),
          const SizedBox(height: 12.0),
          TextFormField(
            controller: _regPasswordController,
            obscureText: true,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.password'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.lock_outline, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
            validator: (val) => AccountRules.validatePassword(val),
          ),
          const SizedBox(height: 12.0),
          TextFormField(
            controller: _regConfirmPasswordController,
            obscureText: true,
            style: TextStyle(color: primaryTextColor),
            decoration: InputDecoration(
              labelText: context.tr('login.confirm_password'),
              labelStyle: TextStyle(color: secondaryTextColor),
              prefixIcon: Icon(Icons.lock_reset_outlined, color: secondaryTextColor),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
            ),
            validator: (val) {
              if (val == null || val.isEmpty) return context.tr('login.confirm_password');
              if (val != _regPasswordController.text) return context.tr('login.confirm_password');
              return null;
            },
          ),
          const SizedBox(height: 12.0),
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('login.keep_logged_in'), style: TextStyle(color: secondaryTextColor, fontSize: 14.0)),
              value: _regKeepMeLoggedIn,
              activeColor: ObsidianUITheme.secondaryAccent,
              onChanged: (val) => setState(() => _regKeepMeLoggedIn = val ?? true),
            ),
          ),
          BirthDateField(key: const Key('register-birth-date'), controller: _regBirthDateController),
          const SizedBox(height: 8.0),
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              key: const Key('register-terms'),
              contentPadding: EdgeInsets.zero,
              title: Text(context.tr('register.agree', 'I agree to the Terms of Service and Privacy Policy'), style: TextStyle(color: secondaryTextColor, fontSize: 14.0)),
              value: _regAgreed,
              activeColor: ObsidianUITheme.secondaryAccent,
              onChanged: (val) => setState(() => _regAgreed = val ?? false),
            ),
          ),
          if (_regAgeBlocked)
            AgeBlockHelp(
              apiService: widget.apiService,
              scope: AgeCheck.signup,
              message: context.tr(
                'register.age_blocked',
                "This account can't be created because it would violate our Terms of Service.",
              ),
              serverUrl: () => _serverUrlController.text.trim(),
              // The date that was refused must not be sent again: it would block the device and waste the one-time code.
              onCleared: () => setState(() {
                _regAgeBlocked = false;
                _regBirthDateController.clear();
              }),
            ),
        ]),
      ),
    );
  }

  Widget _buildRecoverForm(Color primaryTextColor, Color secondaryTextColor, Color borderColor, Color surfaceColor) {
    return Form(
      key: _forgotFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
                color: secondaryTextColor,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => setState(() => _activeTabIndex = 0),
              ),
              const SizedBox(width: 8.0),
              Text(
                context.tr('index.recover_password', 'Recover Password'),
                style: TextStyle(
                  fontSize: 16.0,
                  fontWeight: FontWeight.bold,
                  color: primaryTextColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12.0),
          Container(
            decoration: BoxDecoration(
              color: borderColor,
              borderRadius: BorderRadius.circular(12.0),
              border: Border.all(color: borderColor),
            ),
            padding: const EdgeInsets.all(3.0),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _forgotTabIndex = 0),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      decoration: BoxDecoration(
                        color: _forgotTabIndex == 0 ? ObsidianUITheme.primaryAccent : Colors.transparent,
                        borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                      ),
                      child: Text(
                        context.tr('index.email', 'Email'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.0,
                          color: _forgotTabIndex == 0 ? Colors.white : secondaryTextColor,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _forgotTabIndex = 1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      decoration: BoxDecoration(
                        color: _forgotTabIndex == 1 ? ObsidianUITheme.primaryAccent : Colors.transparent,
                        borderRadius: BorderRadius.circular(ObsidianTokens.radiusPill),
                      ),
                      child: Text(
                        context.tr('index.username_team', 'Username & Team'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.0,
                          color: _forgotTabIndex == 1 ? Colors.white : secondaryTextColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12.0),
          Text(
            _forgotTabIndex == 0
                ? context.tr(
                    'index.enter_your_registered_email_ad',
                    'Enter your registered email address. We will send you a reset token and link.',
                  )
                : context.tr(
                    'login.enter_username_team',
                    'Enter your username and team number. If your account has a registered email, we will send you a reset token.',
                  ),
            style: TextStyle(fontSize: 13.0, color: secondaryTextColor),
          ),
          const SizedBox(height: 14.0),
          if (_forgotTabIndex == 0) ...[
            TextFormField(
              controller: _forgotEmailController,
              keyboardType: TextInputType.emailAddress,
              style: TextStyle(color: primaryTextColor),
              decoration: InputDecoration(
                labelText: context.tr('index.email', 'Email Address'),
                labelStyle: TextStyle(color: secondaryTextColor),
                prefixIcon: Icon(Icons.email_outlined, color: secondaryTextColor),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
              ),
              validator: (val) => val == null || val.trim().isEmpty ? 'Email is required' : null,
            ),
          ] else ...[
            TextFormField(
              controller: _forgotUsernameController,
              style: TextStyle(color: primaryTextColor),
              decoration: InputDecoration(
                labelText: context.tr('login.username', 'Username'),
                labelStyle: TextStyle(color: secondaryTextColor),
                prefixIcon: Icon(Icons.person_outline, color: secondaryTextColor),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
              ),
              validator: (val) => val == null || val.trim().isEmpty ? 'Username is required' : null,
            ),
            const SizedBox(height: 12.0),
            TextFormField(
              controller: _forgotTeamNumberController,
              keyboardType: TextInputType.number,
              style: TextStyle(color: primaryTextColor),
              decoration: InputDecoration(
                labelText: context.tr('login.team_number', 'Team Number'),
                labelStyle: TextStyle(color: secondaryTextColor),
                prefixIcon: Icon(Icons.group_outlined, color: secondaryTextColor),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: borderColor)),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) return 'Team number is required';
                final n = int.tryParse(val.trim());
                if (n == null || n <= 0) return 'Enter a valid team number';
                return null;
              },
            ),
          ],
          const SizedBox(height: 16.0),
          ElevatedButton.icon(
            onPressed: _isSendingForgot ? null : _handleForgotPassword,
            icon: _isSendingForgot
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.send_rounded, size: 18),
            label: Text(
              _isSendingForgot ? 'Sending...' : context.tr('index.send_reset_link', 'Send reset link'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.0),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: ObsidianUITheme.primaryAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12.0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
            ),
          ),
          const SizedBox(height: 12.0),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8.0,
            runSpacing: 4.0,
            children: [
              TextButton(
                onPressed: () => setState(() => _activeTabIndex = 0),
                child: Text(
                  context.tr('index.back_to_sign_in', 'Back to sign in'),
                  style: TextStyle(color: secondaryTextColor, fontSize: 13.0),
                ),
              ),
              TextButton.icon(
                onPressed: () => _openResetPasswordModal(),
                icon: Icon(Icons.vpn_key_outlined, size: 16, color: ObsidianUITheme.primaryAccent),
                label: Text(
                  'Have a token?',
                  style: TextStyle(color: ObsidianUITheme.primaryAccent, fontSize: 13.0, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
