import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../core/app_colors.dart';
import '../core/app_spacing.dart';
import '../core/app_styles.dart';
import '../services/auth_service.dart';
import '../services/toast_service.dart';
import '../utils/constants.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _authService = AuthService();
  
  // Controllers
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _mobileController = TextEditingController();
  final _aadharController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  
  // State variables
  String _selectedCountryCode = Constants.defaultCountryCode;
  File? _profileImage;
  File? _aadharDoc;
  File? _passbookDoc;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;
  bool _isEmailVerified = false;
  bool _isOtpSent = false;
  bool _isLoadingOtp = false;
  bool _isVerifyingOtp = false;
  int _resendTimer = 0;
  Timer? _timer;

  final List<String> _countryCodes = ['+91', '+1', '+44', '+61', '+81', '+86'];

  @override
  void dispose() {
    _timer?.cancel();
    _emailController.dispose();
    _otpController.dispose();
    _fullNameController.dispose();
    _mobileController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _aadharController.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer = 30;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendTimer == 0) {
        timer.cancel();
      } else {
        setState(() {
          _resendTimer--;
        });
      }
    });
  }

  Future<void> _sendOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ToastService.showError(context, 'Please enter a valid email address');
      return;
    }

    setState(() {
      _isLoadingOtp = true;
    });

    try {
      final result = await _authService.sendOtp(email);
      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _isOtpSent = true;
          });
          _startResendTimer();
          ToastService.showSuccess(context, 'OTP sent successfully!');
        } else {
          ToastService.showError(
            context,
            result['message'] as String? ?? 'Failed to send OTP',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ToastService.showError(context, e.toString());
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingOtp = false;
        });
      }
    }
  }

  Future<void> _verifyOtp() async {
    final email = _emailController.text.trim();
    final otp = _otpController.text.trim();

    if (otp.length != 6) {
      ToastService.showError(context, 'Please enter a valid 6-digit OTP');
      return;
    }

    setState(() {
      _isVerifyingOtp = true;
    });

    try {
      final result = await _authService.verifyOtp(email, otp);
      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _isEmailVerified = true;
            _isOtpSent = false;
          });
          ToastService.showSuccess(context, 'Email verified successfully!');
        } else {
          ToastService.showError(
            context,
            result['message'] as String? ?? 'Invalid OTP',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ToastService.showError(context, e.toString());
      }
    } finally {
      if (mounted) {
        setState(() {
          _isVerifyingOtp = false;
        });
      }
    }
  }

  Future<void> _pickImage() async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (image != null) {
        final File imageFile = File(image.path);
        // Safely check length to avoid OS cache sweep errors
        final bytes = await imageFile.readAsBytes();
        final int fileSize = bytes.length;
        
        // Check file size (5MB max)
        if (fileSize > 5 * 1024 * 1024) {
          if (mounted) {
            ToastService.showError(context, 'Image size must be less than 5MB');
          }
          return;
        }

        // Copy to app directory to prevent Android OS cache clearance
        final directory = await getApplicationDocumentsDirectory();
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final extension = path.extension(image.path).isEmpty ? '.jpg' : path.extension(image.path);
        final fileName = 'profile_$timestamp$extension';
        final savedFilePath = path.join(directory.path, fileName);
        final savedImage = await imageFile.copy(savedFilePath);

        setState(() {
          _profileImage = savedImage;
        });
      }
    } catch (e) {
      if (mounted) {
        ToastService.showError(context, 'Failed to pick image: $e');
      }
    }
  }

  Future<void> _pickPdfDocument(bool isAadhar) async {
    if (!kIsWeb) {
      if (Platform.isAndroid || Platform.isIOS) {
        // Request storage permission explicitly to handle legacy/some OS gracefully.
        // On modern Android (SAF) this will quickly be granted or bypassed appropriately.
        final status = await Permission.storage.request();
        if (status.isPermanentlyDenied) {
          if (mounted) {
            ToastService.showError(context, 'Storage permission is required to pick documents');
          }
          openAppSettings();
          return;
        }
      }
    }

    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (result != null) {
        if (kIsWeb) {
          if (mounted) ToastService.showError(context, 'Web file picking is not currently supported.');
          return;
        }

        final String? pickedPath = result.files.single.path;
        if (pickedPath == null) {
          if (mounted) ToastService.showError(context, 'Could not retrieve file path');
          return;
        }

        final File file = File(pickedPath);
        // Safely check length to avoid OS cache sweep errors
        final bytes = await file.readAsBytes();
        final int fileSize = bytes.length;
        
        // Check file size (5MB max)
        if (fileSize > 5 * 1024 * 1024) {
          if (mounted) {
            ToastService.showError(context, 'PDF size must be less than 5MB');
          }
          return;
        }

        // Copy to app directory to prevent Android OS cache clearance
        final directory = await getApplicationDocumentsDirectory();
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final docPrefix = isAadhar ? 'aadhar' : 'passbook';
        final fileName = '${docPrefix}_$timestamp.pdf';
        final savedFilePath = path.join(directory.path, fileName);
        final savedDoc = await file.copy(savedFilePath);

        setState(() {
          if (isAadhar) {
            _aadharDoc = savedDoc;
          } else {
            _passbookDoc = savedDoc;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ToastService.showError(context, 'Failed to pick document: $e');
      }
    }
  }

  String? _validateAadharNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Aadhar number is required';
    }
    if (!RegExp(r'^\d{12}$').hasMatch(value)) {
      return 'Aadhar number must be exactly 12 digits';
    }
    return null;
  }

  String? _validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Full name is required';
    }
    if (value.trim().length < 2) {
      return 'Full name must be at least 2 characters';
    }
    return null;
  }

  String? _validateMobileNumber(String? value) {
    if (value == null || value.isEmpty) {
      return 'Mobile number is required';
    }
    if (!RegExp(r'^[0-9]+$').hasMatch(value)) {
      return 'Mobile number must contain only digits';
    }
    if (value.length < 10 || value.length > 15) {
      return 'Mobile number must be 10-15 digits';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Password is required';
    }
    if (value.length < 6) {
      return 'Password must be at least 6 characters';
    }
    // Check for at least one letter and one number
    if (!RegExp(r'^(?=.*[A-Za-z])(?=.*\d)').hasMatch(value)) {
      return 'Password must contain both letters and numbers';
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Please confirm your password';
    }
    if (value != _passwordController.text) {
      return 'Passwords do not match';
    }
    return null;
  }

  Future<void> _register() async {
    if (!_isEmailVerified) {
      ToastService.showError(context, 'Please verify your email address first');
      return;
    }

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_aadharDoc == null) {
      ToastService.showError(context, 'Please upload your Aadhar Card (PDF)');
      return;
    }

    if (_passbookDoc == null) {
      ToastService.showError(context, 'Please upload your Passbook (PDF)');
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final result = await _authService.register(
        fullName: _fullNameController.text.trim(),
        email: _emailController.text.trim(),
        countryCode: _selectedCountryCode,
        mobileNumber: _mobileController.text.trim(),
        password: _passwordController.text,
        role: 'worker',
        profileImagePath: _profileImage?.path,
        aadharNumber: _aadharController.text.trim(),
        aadharCardPath: _aadharDoc?.path,
        passbookPath: _passbookDoc?.path,
      );

      if (mounted) {
        if (result['success'] == true) {
          ToastService.showSuccess(context, 'Registration successful! Please login.');
          Navigator.of(context).pop(); // Go back to login screen
        } else {
          ToastService.showError(
            context,
            result['message'] as String? ?? 'Registration failed',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ToastService.showError(
          context,
          e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Register'),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textOnPrimary,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: AppSpacing.paddingLG,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.md),
                
                // Title
                Text(
                  'Create Account',
                  style: AppStyles.heading1,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Fill in your details to register',
                  style: AppStyles.bodyTextSecondary,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),

                // Profile Image Upload
                Center(
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 60,
                        backgroundColor: AppColors.primaryLight,
                        backgroundImage: _profileImage != null
                            ? FileImage(_profileImage!)
                            : null,
                        child: _profileImage == null
                            ? const Icon(
                                Icons.person,
                                size: 60,
                                color: AppColors.primary,
                              )
                            : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: _pickImage,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.camera_alt,
                              color: AppColors.textOnPrimary,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Profile Picture (Optional)',
                  style: AppStyles.caption,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),

                // Email field & OTP Section
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _emailController,
                        enabled: !_isEmailVerified,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          labelText: 'Email Address *',
                          hintText: 'Enter your email',
                          prefixIcon: const Icon(Icons.email_outlined),
                          border: OutlineInputBorder(
                            borderRadius: AppSpacing.borderRadiusSM,
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Email is required';
                          }
                          if (!value.contains('@')) {
                            return 'Enter a valid email';
                          }
                          return null;
                        },
                      ),
                    ),
                    if (_isEmailVerified)
                      const Padding(
                        padding: EdgeInsets.only(left: AppSpacing.md, top: 16),
                        child: Icon(Icons.check_circle, color: Colors.green, size: 28),
                      )
                    else if (!_isOtpSent)
                      Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.sm),
                        child: SizedBox(
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _isLoadingOtp ? null : _sendOtp,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.textOnPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: AppSpacing.borderRadiusSM,
                              ),
                            ),
                            child: _isLoadingOtp
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                    ),
                                  )
                                : const Text('Send OTP'),
                          ),
                        ),
                      ),
                  ],
                ),
                
                // OTP Field - Animated Expansion
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  child: _isOtpSent && !_isEmailVerified
                      ? Column(
                          children: [
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    controller: _otpController,
                                    keyboardType: TextInputType.number,
                                    maxLength: 6,
                                    decoration: InputDecoration(
                                      labelText: 'Enter OTP',
                                      hintText: '6-digit code',
                                      prefixIcon: const Icon(Icons.password),
                                      counterText: '',
                                      border: OutlineInputBorder(
                                        borderRadius: AppSpacing.borderRadiusSM,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                SizedBox(
                                  height: 56,
                                  child: ElevatedButton(
                                    onPressed: _isVerifyingOtp ? null : _verifyOtp,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primary,
                                      foregroundColor: AppColors.textOnPrimary,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: AppSpacing.borderRadiusSM,
                                      ),
                                    ),
                                    child: _isVerifyingOtp
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                            ),
                                          )
                                        : const Text('Verify'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'OTP sent to your email',
                                  style: AppStyles.caption.copyWith(color: AppColors.primary),
                                ),
                                TextButton(
                                  onPressed: _resendTimer == 0 && !_isLoadingOtp ? _sendOtp : null,
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    _resendTimer > 0 ? 'Resend in ${_resendTimer}s' : 'Resend OTP',
                                    style: AppStyles.caption.copyWith(
                                      color: _resendTimer == 0 ? AppColors.primary : AppColors.textSecondary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(height: AppSpacing.md),

                // Full Name
                TextFormField(
                  controller: _fullNameController,
                  decoration: InputDecoration(
                    labelText: 'Full Name',
                    hintText: 'Enter your full name',
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(
                      borderRadius: AppSpacing.borderRadiusSM,
                    ),
                  ),
                  textCapitalization: TextCapitalization.words,
                  validator: _validateFullName,
                ),
                const SizedBox(height: AppSpacing.md),

                // Country Code and Mobile Number
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Country Code Dropdown
                    SizedBox(
                      width: 100,
                      child: DropdownButtonFormField<String>(
                        value: _selectedCountryCode,
                        decoration: InputDecoration(
                          labelText: 'Code',
                          border: OutlineInputBorder(
                            borderRadius: AppSpacing.borderRadiusSM,
                          ),
                        ),
                        items: _countryCodes.map((code) {
                          return DropdownMenuItem(
                            value: code,
                            child: Text(code),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() {
                            _selectedCountryCode = value!;
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    // Mobile Number
                    Expanded(
                      child: TextFormField(
                        controller: _mobileController,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: 'Mobile Number',
                          hintText: 'Enter mobile number',
                          prefixIcon: const Icon(Icons.phone),
                          border: OutlineInputBorder(
                            borderRadius: AppSpacing.borderRadiusSM,
                          ),
                        ),
                        validator: _validateMobileNumber,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // Aadhar Number
                TextFormField(
                  controller: _aadharController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Aadhar Number *',
                    hintText: 'Enter 12-digit Aadhar number',
                    prefixIcon: const Icon(Icons.credit_card),
                    border: OutlineInputBorder(
                      borderRadius: AppSpacing.borderRadiusSM,
                    ),
                  ),
                  maxLength: 12,
                  validator: _validateAadharNumber,
                ),
                const SizedBox(height: AppSpacing.md),

                // Aadhar Document Upload
                OutlinedButton.icon(
                  onPressed: () => _pickPdfDocument(true),
                  icon: const Icon(Icons.upload_file),
                  label: Text(_aadharDoc != null
                      ? 'Aadhar: ${_aadharDoc!.path.split('/').last.split('\\').last}'
                      : 'Upload Aadhar Card (PDF) *'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: BorderSide(
                      color: _aadharDoc != null ? AppColors.primary : AppColors.border,
                    ),
                    alignment: Alignment.centerLeft,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Passbook Document Upload
                OutlinedButton.icon(
                  onPressed: () => _pickPdfDocument(false),
                  icon: const Icon(Icons.upload_file),
                  label: Text(_passbookDoc != null
                      ? 'Passbook: ${_passbookDoc!.path.split('/').last.split('\\').last}'
                      : 'Upload Passbook (PDF) *'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: BorderSide(
                      color: _passbookDoc != null ? AppColors.primary : AppColors.border,
                    ),
                    alignment: Alignment.centerLeft,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Password
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    hintText: 'Enter your password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility
                            : Icons.visibility_off,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                    border: OutlineInputBorder(
                      borderRadius: AppSpacing.borderRadiusSM,
                    ),
                  ),
                  validator: _validatePassword,
                ),
                const SizedBox(height: AppSpacing.md),

                // Confirm Password
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  decoration: InputDecoration(
                    labelText: 'Confirm Password',
                    hintText: 'Re-enter your password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword
                            ? Icons.visibility
                            : Icons.visibility_off,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscureConfirmPassword = !_obscureConfirmPassword;
                        });
                      },
                    ),
                    border: OutlineInputBorder(
                      borderRadius: AppSpacing.borderRadiusSM,
                    ),
                  ),
                  validator: _validateConfirmPassword,
                ),
                const SizedBox(height: AppSpacing.lg),

                // Register Button
                ElevatedButton(
                  onPressed: (!_isEmailVerified || _isLoading) ? null : _register,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.textOnPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppSpacing.borderRadiusSM,
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        )
                      : Text(
                          'Register',
                          style: AppStyles.buttonText,
                        ),
                ),
                const SizedBox(height: AppSpacing.md),

                // Back to Login
                TextButton(
                  onPressed: _isLoading
                      ? null
                      : () {
                          Navigator.of(context).pop();
                        },
                  child: const Text('Back to Login'),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
