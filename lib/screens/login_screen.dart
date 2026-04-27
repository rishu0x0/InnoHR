import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../screens/worker/worker_dashboard.dart';
import '../screens/registration_screen.dart';
import '../screens/forgot_password_screen.dart';
import '../widgets/otp_verification.dart';
import '../core/app_colors.dart';
import '../core/app_styles.dart';
import '../core/app_spacing.dart';
import '../utils/input_formatters.dart';
import '../services/api_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _mobileController = TextEditingController();
  final _passwordController = TextEditingController();
  final _govOtpController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _mobileController.dispose();
    _passwordController.dispose();
    _govOtpController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    final success = await authProvider.login(
      mobileNumber: _mobileController.text.trim(),
      password: _passwordController.text.trim(),
    );

    if (!mounted) return;

    if (success) {
      if (authProvider.requiresLoginOtp) {
        _govOtpController.clear();
        // Send OTP via MSG91 then show the bottom sheet
        final verified = await _sendMsg91OtpAndShowSheet(authProvider);
        if (verified == true && mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const WorkerDashboard()),
          );
        }
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const WorkerDashboard()),
        );
      }
    } else {
      if (authProvider.deviceConflict && mounted) {
        _showDeviceConflictDialog(authProvider);
      } else {
        // Show error with retry option
        _showLoginErrorDialog(authProvider);
      }
    }
  }

  /// Shows login error dialog with retry option that clears connection cache
  void _showLoginErrorDialog(AuthProvider authProvider) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Connection Error'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(authProvider.errorMessage ?? 'Login failed'),
            const SizedBox(height: 16),
            const Text(
              'This is often a cache issue. Try:',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            const Text(
              '1. Clearing the connection cache\n'
              '2. Ensuring device is on same network\n'
              '3. Checking the backend server is running',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              authProvider.clearError();
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
            onPressed: () async {
              Navigator.pop(dialogContext);
              // Clear HTTP connection cache
              ApiService().clearConnectionCache();
              authProvider.clearError();
              // Retry login
              if (mounted) {
                _login();
              }
            },
          ),
        ],
      ),
    );
  }

  /// Shows device conflict dialog when user is logged in on another device.
  /// User can choose to log out from the other device or cancel.
  void _showDeviceConflictDialog(AuthProvider authProvider) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Active Session Detected'),
        content: const Text(
          'You are currently logged in on another device. '
          'Do you want to log out from that device and log in here?',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              authProvider.clearDeviceConflict();
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              final success = await authProvider.forceLogin(
                mobileNumber: _mobileController.text.trim(),
                password: _passwordController.text.trim(),
              );
              if (success && mounted) {
                Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const WorkerDashboard()),
                );
              } else if (!success && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(authProvider.errorMessage ?? 'Force login failed'),
                    backgroundColor: AppColors.error,
                  ),
                );
              }
            },
            child: const Text('Log Out Other Device'),
          ),
        ],
      ),
    );
  }

  /// Sends OTP via MSG91 SDK, then shows the verification bottom sheet.
  Future<bool?> _sendMsg91OtpAndShowSheet(AuthProvider authProvider) async {
    final countryCode = authProvider.pendingOtpCountryCode ?? '+91';
    final mobileNumber = authProvider.pendingOtpMobileNumber ?? '';

    // Build the MSG91 identifier (e.g. "917000000001")
    final identifier = Msg91OtpService.buildIdentifier(countryCode, mobileNumber);

    // Send OTP via MSG91
    final sendResult = await Msg91OtpService.sendOtp(identifier);

    if (!mounted) return false;

    if (sendResult['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(sendResult['message'] as String? ?? 'Failed to send OTP'),
          backgroundColor: AppColors.error,
        ),
      );
      authProvider.cancelLoginOtp();
      return false;
    }

    // OTP sent successfully — show the verification sheet
    return _showGovOfficialOtpSheet(identifier);
  }

  /// Shows the OTP verification bottom sheet for government officials.
  /// Uses MSG91 SDK to verify the OTP, then calls the backend to issue tokens.
  Future<bool?> _showGovOfficialOtpSheet(String msg91Identifier) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        bool verifying = false;
        bool resending = false;
        String? sheetError;
        int resendTimer = 30;

        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            // Start a resend countdown
            void startResendTimer() {
              resendTimer = 30;
              Future.doWhile(() async {
                await Future.delayed(const Duration(seconds: 1));
                if (!sheetContext.mounted) return false;
                if (resendTimer <= 0) return false;
                setSheetState(() => resendTimer--);
                return resendTimer > 0;
              });
            }

            // Auto-start timer (only once, when resendTimer is exactly 30)
            if (resendTimer == 30) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                startResendTimer();
              });
            }

            return Container(
              decoration: BoxDecoration(
                color: Theme.of(sheetContext).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              padding: EdgeInsets.only(
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                top: AppSpacing.lg,
                bottom: MediaQuery.of(sheetContext).viewInsets.bottom + AppSpacing.xl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Drag handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // Lock icon
                  Center(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.shield_outlined, size: 28, color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  Text(
                    'Verify Your Identity',
                    style: AppStyles.heading2,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'An OTP has been sent to your registered mobile number. Please enter it below to continue.',
                    style: AppStyles.bodyTextSecondary,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // OTP input
                  TextFormField(
                    controller: _govOtpController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textAlign: TextAlign.center,
                    style: AppStyles.heading2.copyWith(letterSpacing: 8),
                    decoration: const InputDecoration(
                      labelText: 'Enter OTP',
                      hintText: '• • • • • •',
                      counterText: '',
                      prefixIcon: Icon(Icons.password_outlined),
                    ),
                  ),

                  if (sheetError != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      padding: AppSpacing.paddingSM,
                      decoration: BoxDecoration(
                        color: AppColors.errorContainer,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSM),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.error, size: 16),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              sheetError!,
                              style: AppStyles.captionBold.copyWith(color: AppColors.error),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: AppSpacing.lg),

                  ElevatedButton(
                    onPressed: verifying
                        ? null
                        : () async {
                            final otp = _govOtpController.text.trim();
                            if (otp.length != 6) {
                              setSheetState(() => sheetError = 'Please enter a valid 6-digit OTP');
                              return;
                            }

                            setSheetState(() {
                              verifying = true;
                              sheetError = null;
                            });

                            // Step 1: Verify OTP via MSG91
                            final verifyResult = await Msg91OtpService.verifyOtp(msg91Identifier, otp);

                            if (verifyResult['success'] != true) {
                              setSheetState(() {
                                verifying = false;
                                sheetError = verifyResult['message'] as String? ?? 'Invalid OTP';
                              });
                              return;
                            }

                            // Step 2: OTP verified — ask backend to issue tokens
                            final authProvider =
                                Provider.of<AuthProvider>(sheetContext, listen: false);
                            final ok = await authProvider.verifyLoginOtp();

                            if (ok) {
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop(true);
                              }
                            } else {
                              setSheetState(() {
                                verifying = false;
                                sheetError = authProvider.errorMessage ?? 'Login failed';
                              });
                              authProvider.clearError();
                            }
                          },
                    child: verifying
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Verify OTP'),
                  ),

                  const SizedBox(height: AppSpacing.sm),

                  // Resend OTP button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: (resendTimer > 0 || resending)
                            ? null
                            : () async {
                                setSheetState(() => resending = true);
                                final result = await Msg91OtpService.resendOtp(msg91Identifier);
                                if (sheetContext.mounted) {
                                  if (result['success'] == true) {
                                    startResendTimer();
                                    setSheetState(() {
                                      resending = false;
                                      sheetError = null;
                                    });
                                  } else {
                                    setSheetState(() {
                                      resending = false;
                                      sheetError = result['message'] as String? ?? 'Failed to resend OTP';
                                    });
                                  }
                                }
                              },
                        child: resending
                            ? const SizedBox(
                                width: 16, height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(
                                resendTimer > 0 ? 'Resend in ${resendTimer}s' : 'Resend OTP',
                              ),
                      ),
                      const Text('  •  '),
                      TextButton(
                        onPressed: verifying
                            ? null
                            : () {
                                final authProvider =
                                    Provider.of<AuthProvider>(sheetContext, listen: false);
                                authProvider.cancelLoginOtp();
                                Navigator.of(sheetContext).pop(false);
                              },
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthProvider>().isLoading;
    final errorMessage = context.watch<AuthProvider>().errorMessage;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Logo / Branding
                  const SizedBox(height: AppSpacing.xxl),
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.dashboard_customize, size: 32, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  Text('Welcome', style: AppStyles.heading1, textAlign: TextAlign.center),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Log in to your account to continue',
                    style: AppStyles.bodyTextSecondary,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xl * 1.5),

                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
                      boxShadow: AppColors.subtleShadow,
                    ),
                    padding: AppSpacing.paddingLG,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Mobile Number
                        TextFormField(
                          controller: _mobileController,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [MobileNumberInputFormatter()],
                          maxLength: 10,
                          style: AppStyles.bodyText,
                          decoration: const InputDecoration(
                            labelText: 'Mobile Number',
                            hintText: 'Enter 10-digit number',
                            prefixIcon: Icon(Icons.phone_outlined),
                            counterText: '',
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Mobile number is required';
                            if (value.length != 10) return 'Mobile number must be 10 digits';
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),

                        // Password
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          style: AppStyles.bodyText,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            hintText: 'Enter your password',
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                              onPressed: () =>
                                  setState(() => _obscurePassword = !_obscurePassword),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) return 'Required';
                            return null;
                          },
                        ),

                        // Forgot Password link
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: isLoading
                                ? null
                                : () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => const ForgotPasswordScreen(),
                                      ),
                                    ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 0, vertical: AppSpacing.xs),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              'Forgot Password?',
                              style: AppStyles.captionBold.copyWith(color: AppColors.primary),
                            ),
                          ),
                        ),

                        if (errorMessage != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Container(
                            padding: AppSpacing.paddingSM,
                            decoration: BoxDecoration(
                              color: AppColors.errorContainer,
                              borderRadius: BorderRadius.circular(AppSpacing.radiusSM),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline, color: AppColors.error, size: 16),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    errorMessage,
                                    style: AppStyles.captionBold.copyWith(color: AppColors.error),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        const SizedBox(height: AppSpacing.lg),

                        ElevatedButton(
                          onPressed: isLoading ? null : _login,
                          child: isLoading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text('Log In'),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: AppSpacing.xl),

                  // Registration Link
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Don\'t have an account?', style: AppStyles.bodyTextSecondary),
                      TextButton(
                        onPressed: isLoading
                            ? null
                            : () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const RegistrationScreen(),
                                  ),
                                ),
                        child: const Text('Register'),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
