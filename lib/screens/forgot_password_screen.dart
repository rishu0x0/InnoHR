import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/app_colors.dart';
import '../core/app_spacing.dart';
import '../core/app_styles.dart';
import '../providers/auth_provider.dart';
import '../utils/input_formatters.dart';
import '../widgets/otp_verification.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _mobileController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _mobileFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();

  String _selectedCountryCode = '+91';
  bool _otpSent = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  int _resendTimer = 0;
  bool _isResending = false;

  final List<String> _countryCodes = ['+91', '+1', '+44', '+61', '+81', '+86'];

  @override
  void dispose() {
    _mobileController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer = 30;
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      if (_resendTimer <= 0) return false;
      setState(() => _resendTimer--);
      return _resendTimer > 0;
    });
  }

  Future<void> _sendOtp() async {
    if (!_mobileFormKey.currentState!.validate()) return;

    final mobileNumber = _mobileController.text.trim();
    final auth = Provider.of<AuthProvider>(context, listen: false);

    // Step 1: Validate user exists in database
    final userExists = await auth.forgotPassword(
      mobileNumber: mobileNumber,
      countryCode: _selectedCountryCode,
    );

    if (!mounted) return;

    if (!userExists) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.errorMessage ?? 'User not found'),
          backgroundColor: AppColors.error,
        ),
      );
      auth.clearError();
      return;
    }

    // Step 2: Send OTP via MSG91 (client-side)
    final identifier = Msg91OtpService.buildIdentifier(_selectedCountryCode, mobileNumber);
    final otpResult = await Msg91OtpService.sendOtp(identifier);

    if (mounted) {
      if (otpResult['success'] == true) {
        setState(() {
          _otpSent = true;
          _otpController.clear();
        });
        _startResendTimer();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('OTP sent to your registered mobile number'),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(otpResult['message'] as String? ?? 'Failed to send OTP'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _resendOtp() async {
    final mobileNumber = _mobileController.text.trim();
    setState(() => _isResending = true);

    // Resend OTP via MSG91 (client-side)
    final identifier = Msg91OtpService.buildIdentifier(_selectedCountryCode, mobileNumber);
    final otpResult = await Msg91OtpService.resendOtp(identifier);

    if (mounted) {
      if (otpResult['success'] == true) {
        setState(() => _isResending = false);
        _startResendTimer();
        _otpController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('OTP resent successfully'),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        setState(() => _isResending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(otpResult['message'] as String? ?? 'Failed to resend OTP'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _resetPassword() async {
    if (!_resetFormKey.currentState!.validate()) return;

    final otp = _otpController.text.trim();
    final mobileNumber = _mobileController.text.trim();

    // Step 1: Verify OTP via MSG91 (client-side)
    final identifier = Msg91OtpService.buildIdentifier(_selectedCountryCode, mobileNumber);
    final verifyResult = await Msg91OtpService.verifyOtp(identifier, otp);

    if (mounted && verifyResult['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(verifyResult['message'] as String? ?? 'Invalid OTP'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (!mounted) return;

    // Step 2: OTP verified — reset password via backend
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final success = await auth.resetPassword(
      mobileNumber: mobileNumber,
      countryCode: _selectedCountryCode,
      otp: otp,
      newPassword: _newPasswordController.text,
    );

    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password reset successfully. Please log in.'),
            backgroundColor: AppColors.success,
          ),
        );
        Navigator.of(context).pop();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(auth.errorMessage ?? 'Failed to reset password'),
            backgroundColor: AppColors.error,
          ),
        );
        auth.clearError();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.watch<AuthProvider>().isLoading;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        title: const Text('Forgot Password'),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textOnPrimary,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppSpacing.xl),

              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.lock_reset_outlined, size: 32, color: AppColors.primary),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              Text(
                _otpSent ? 'Reset Your Password' : 'Forgot Password?',
                style: AppStyles.heading1,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                _otpSent
                    ? 'Enter the OTP sent to your mobile and choose a new password'
                    : 'Enter your registered mobile number to receive an OTP',
                style: AppStyles.bodyTextSecondary,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),

              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusLG),
                  boxShadow: AppColors.subtleShadow,
                ),
                padding: AppSpacing.paddingLG,
                child: !_otpSent ? _buildMobileStep(isLoading) : _buildResetStep(isLoading),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileStep(bool isLoading) {
    return Form(
      key: _mobileFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: DropdownButtonFormField<String>(
                  value: _selectedCountryCode,
                  decoration: const InputDecoration(labelText: 'Code'),
                  items: _countryCodes
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedCountryCode = v!),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: TextFormField(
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
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Mobile number is required';
                    if (v.trim().length != 10) return 'Mobile number must be 10 digits';
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ElevatedButton(
            onPressed: isLoading ? null : _sendOtp,
            child: isLoading
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Send OTP'),
          ),
        ],
      ),
    );
  }

  Widget _buildResetStep(bool isLoading) {
    return Form(
      key: _resetFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Mobile number (read-only)
          TextFormField(
            controller: _mobileController,
            enabled: false,
            decoration: InputDecoration(
              labelText: 'Mobile Number',
              prefixIcon: const Icon(Icons.phone_outlined),
              suffixIcon: TextButton(
                onPressed: isLoading ? null : () => setState(() => _otpSent = false),
                child: const Text('Change'),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // OTP
          TextFormField(
            controller: _otpController,
            keyboardType: TextInputType.number,
            maxLength: 6,
            style: AppStyles.bodyText,
            decoration: const InputDecoration(
              labelText: 'OTP',
              hintText: 'Enter 6-digit OTP',
              prefixIcon: Icon(Icons.password_outlined),
              counterText: '',
            ),
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Required';
              if (v.trim().length != 6) return 'OTP must be 6 digits';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),

          // New Password
          TextFormField(
            controller: _newPasswordController,
            obscureText: _obscureNew,
            style: AppStyles.bodyText,
            decoration: InputDecoration(
              labelText: 'New Password',
              hintText: 'At least 6 characters',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(_obscureNew ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscureNew = !_obscureNew),
              ),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Required';
              if (v.length < 6) return 'Minimum 6 characters';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),

          // Confirm Password
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _obscureConfirm,
            style: AppStyles.bodyText,
            decoration: InputDecoration(
              labelText: 'Confirm Password',
              hintText: 'Re-enter new password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(_obscureConfirm ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
              ),
            ),
            validator: (v) {
              if (v == null || v.isEmpty) return 'Required';
              if (v != _newPasswordController.text) return 'Passwords do not match';
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.lg),

          ElevatedButton(
            onPressed: isLoading ? null : _resetPassword,
            child: isLoading
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Reset Password'),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: (_resendTimer > 0 || _isResending || isLoading) ? null : _resendOtp,
            child: _isResending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    _resendTimer > 0 ? 'Resend OTP in ${_resendTimer}s' : 'Resend OTP',
                  ),
          ),
        ],
      ),
    );
  }
}
