import 'dart:io';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:provider/provider.dart';
import '../core/app_colors.dart';
import '../core/app_spacing.dart';
import '../core/app_styles.dart';
import '../providers/auth_provider.dart';
import '../services/auth_service.dart';
import '../services/toast_service.dart';
import '../utils/constants.dart';
import '../utils/input_formatters.dart';
import '../widgets/otp_verification.dart';
import 'worker/worker_dashboard.dart';

class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({super.key});

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 1, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Register'),
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textOnPrimary,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.textOnPrimary,
          labelColor: AppColors.textOnPrimary,
          unselectedLabelColor: AppColors.textOnPrimary.withValues(alpha: 0.6),
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          unselectedLabelStyle: const TextStyle(fontSize: 14),
          tabs: const [
            Tab(text: 'Outsourced Personnel'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _WorkerRegistrationTab(),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// TAB 1: Worker Registration (existing flow, extracted into widget)
// ═══════════════════════════════════════════════════════════════════

class _WorkerRegistrationTab extends StatefulWidget {
  const _WorkerRegistrationTab();

  @override
  State<_WorkerRegistrationTab> createState() => _WorkerRegistrationTabState();
}

class _WorkerRegistrationTabState extends State<_WorkerRegistrationTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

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
  final String _selectedCountryCode = Constants.defaultCountryCode;
  File? _profileImage;
  File? _aadharDoc;
  File? _passbookDoc;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;
  bool _isAadhaarVerified = false;
  bool _isOtpSent = false;
  bool _isLoadingOtp = false;
  bool _isVerifyingOtp = false;
  int _resendTimer = 0;
  Timer? _timer;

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

  Future<void> _sendAadhaarOtp() async {
    final aadhaar = _aadharController.text.trim();
    if (aadhaar.isEmpty || !RegExp(r'^\d{12}$').hasMatch(aadhaar)) {
      ToastService.showError(context, 'Please enter a valid 12-digit Aadhaar number');
      return;
    }

    setState(() {
      _isLoadingOtp = true;
    });

    try {
      final result = await _authService.sendAadhaarOtp(aadhaar);
      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _isOtpSent = true;
          });
          _startResendTimer();
          ToastService.showSuccess(context, 'OTP sent to Aadhaar-linked mobile!');
        } else {
          ToastService.showError(
            context,
            result['message'] as String? ?? 'Failed to send OTP',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ToastService.showError(context, e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingOtp = false;
        });
      }
    }
  }

  Future<void> _verifyAadhaarOtp() async {
    final aadhaar = _aadharController.text.trim();
    final otp = _otpController.text.trim();

    if (otp.length != 6) {
      ToastService.showError(context, 'Please enter a valid 6-digit OTP');
      return;
    }

    setState(() {
      _isVerifyingOtp = true;
    });

    try {
      final result = await _authService.verifyAadhaarOtp(aadhaar, otp);
      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _isAadhaarVerified = true;
            _isOtpSent = false;
          });
          ToastService.showSuccess(context, 'Aadhaar verified successfully!');
        } else {
          ToastService.showError(
            context,
            result['message'] as String? ?? 'Verification failed',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ToastService.showError(context, e.toString().replaceFirst('Exception: ', ''));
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
        final bytes = await imageFile.readAsBytes();
        final int fileSize = bytes.length;

        if (fileSize > 5 * 1024 * 1024) {
          if (mounted) {
            ToastService.showError(context, 'Image size must be less than 5MB');
          }
          return;
        }

        final directory = await getApplicationDocumentsDirectory();
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final extension = path.extension(image.path).isEmpty
            ? '.jpg'
            : path.extension(image.path);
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
        final status = await Permission.storage.request();
        if (status.isPermanentlyDenied) {
          if (mounted) {
            ToastService.showError(
                context, 'Storage permission is required to pick documents');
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
          if (mounted) {
            ToastService.showError(
                context, 'Web file picking is not currently supported.');
          }
          return;
        }

        final String? pickedPath = result.files.single.path;
        if (pickedPath == null) {
          if (mounted) {
            ToastService.showError(context, 'Could not retrieve file path');
          }
          return;
        }

        final File file = File(pickedPath);
        final bytes = await file.readAsBytes();
        final int fileSize = bytes.length;

        if (fileSize > 5 * 1024 * 1024) {
          if (mounted) {
            ToastService.showError(context, 'PDF size must be less than 5MB');
          }
          return;
        }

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
    if (value == null || value.trim().isEmpty) return 'Aadhaar number is required';
    if (!RegExp(r'^\d{12}$').hasMatch(value)) return 'Aadhaar number must be exactly 12 digits';
    return null;
  }

  String? _validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) return 'Full name is required';
    if (value.trim().length < 2) return 'Full name must be at least 2 characters';
    return null;
  }

  String? _validateMobileNumber(String? value) {
    if (value == null || value.isEmpty) return 'Mobile number is required';
    if (!RegExp(r'^[0-9]+$').hasMatch(value)) return 'Mobile number must contain only digits';
    if (value.length < 10 || value.length > 15) return 'Mobile number must be 10-15 digits';
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Password is required';
    if (value.length < 6) return 'Password must be at least 6 characters';
    if (!RegExp(r'^(?=.*[A-Za-z])(?=.*\d)').hasMatch(value)) return 'Password must contain both letters and numbers';
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != _passwordController.text) return 'Passwords do not match';
    return null;
  }

  Future<void> _register() async {
    if (!_isAadhaarVerified) {
      ToastService.showError(context, 'Please verify your Aadhaar number first');
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_aadharDoc == null) {
      ToastService.showError(context, 'Please upload your Aadhaar Card (PDF)');
      return;
    }
    if (_passbookDoc == null) {
      ToastService.showError(context, 'Please upload your Passbook (PDF)');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final result = await _authService.register(
        fullName: _fullNameController.text.trim(),
        email: _emailController.text.trim().isNotEmpty ? _emailController.text.trim() : null,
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
          ToastService.showSuccess(
              context, 'Registration successful! Please login.');
          Navigator.of(context).pop();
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
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: AppSpacing.paddingLG,
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppSpacing.md),
              Text('Create Account', style: AppStyles.heading1, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.sm),
              Text('Verify your Aadhaar to get started', style: AppStyles.bodyTextSecondary, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.xl),

              // ── Step 1: Aadhaar Number + Send OTP ──
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _aadharController,
                      enabled: !_isAadhaarVerified,
                      keyboardType: TextInputType.number,
                      maxLength: 12,
                      decoration: InputDecoration(
                        labelText: 'Aadhaar Number *',
                        hintText: 'Enter 12-digit Aadhaar',
                        prefixIcon: const Icon(Icons.credit_card),
                        counterText: '',
                        border: OutlineInputBorder(borderRadius: AppSpacing.borderRadiusSM),
                      ),
                      validator: _validateAadharNumber,
                    ),
                  ),
                  if (_isAadhaarVerified)
                    const Padding(
                      padding: EdgeInsets.only(left: AppSpacing.md, top: 16),
                      child: Icon(Icons.verified, color: Colors.green, size: 28),
                    )
                  else if (!_isOtpSent)
                    Padding(
                      padding: const EdgeInsets.only(left: AppSpacing.sm),
                      child: SizedBox(
                        height: 56,
                        child: ElevatedButton(
                          onPressed: _isLoadingOtp ? null : _sendAadhaarOtp,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.textOnPrimary,
                            shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusSM),
                          ),
                          child: _isLoadingOtp
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)))
                              : const Text('Send OTP'),
                        ),
                      ),
                    ),
                ],
              ),

              // ── Step 2: OTP Entry + Verify ──
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                child: _isOtpSent && !_isAadhaarVerified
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
                                    border: OutlineInputBorder(borderRadius: AppSpacing.borderRadiusSM),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              SizedBox(
                                height: 56,
                                child: ElevatedButton(
                                  onPressed: _isVerifyingOtp ? null : _verifyAadhaarOtp,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: AppColors.textOnPrimary,
                                    shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusSM),
                                  ),
                                  child: _isVerifyingOtp
                                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)))
                                      : const Text('Verify'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('OTP sent to Aadhaar-linked mobile', style: AppStyles.caption.copyWith(color: AppColors.primary)),
                              TextButton(
                                onPressed: _resendTimer == 0 && !_isLoadingOtp ? _sendAadhaarOtp : null,
                                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                child: Text(
                                  _resendTimer > 0 ? 'Resend in ${_resendTimer}s' : 'Resend OTP',
                                  style: AppStyles.caption.copyWith(color: _resendTimer == 0 ? AppColors.primary : AppColors.textSecondary, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: AppSpacing.md),

              // ── Step 3: Remaining Fields (unlocked after Aadhaar verification) ──
              AnimatedSize(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeInOut,
                child: _isAadhaarVerified
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Verified banner
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: AppSpacing.borderRadiusSM,
                              border: Border.all(color: Colors.green.shade200),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.verified_user, color: Colors.green.shade700, size: 20),
                                const SizedBox(width: 8),
                                Text('Aadhaar verified — complete your registration', style: AppStyles.caption.copyWith(color: Colors.green.shade700, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          // Profile Image Upload
                          Center(
                            child: Stack(
                              children: [
                                CircleAvatar(
                                  radius: 60,
                                  backgroundColor: AppColors.primaryLight,
                                  backgroundImage: _profileImage != null ? FileImage(_profileImage!) : null,
                                  child: _profileImage == null
                                      ? const Icon(Icons.person, size: 60, color: AppColors.primary)
                                      : null,
                                ),
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: GestureDetector(
                                    onTap: _pickImage,
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                                      child: const Icon(Icons.camera_alt, color: AppColors.textOnPrimary, size: 20),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text('Profile Picture (Optional)', style: AppStyles.caption, textAlign: TextAlign.center),
                          const SizedBox(height: AppSpacing.lg),

                          // Full Name
                          TextFormField(
                            controller: _fullNameController,
                            decoration: InputDecoration(labelText: 'Full Name', hintText: 'Enter your full name', prefixIcon: const Icon(Icons.person_outline), border: OutlineInputBorder(borderRadius: AppSpacing.borderRadiusSM)),
                            textCapitalization: TextCapitalization.words,
                            validator: _validateFullName,
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // Email (optional)
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: InputDecoration(
                              labelText: 'Email Address (Optional)',
                              hintText: 'Enter your email',
                              prefixIcon: const Icon(Icons.email_outlined),
                              border: OutlineInputBorder(borderRadius: AppSpacing.borderRadiusSM),
                            ),
                            validator: (value) {
                              if (value != null && value.trim().isNotEmpty && !value.contains('@')) {
                                return 'Enter a valid email';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // Mobile Number
                          TextFormField(
                            controller: _mobileController,
                            keyboardType: TextInputType.phone,
                            inputFormatters: [MobileNumberInputFormatter()],
                            maxLength: 10,
                            decoration: InputDecoration(
                              labelText: 'Mobile Number',
                              hintText: 'Enter 10-digit number',
                              prefixIcon: const Icon(Icons.phone),
                              prefixText: '+91 ',
                              prefixStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                              counterText: '',
                              border: OutlineInputBorder(borderRadius: AppSpacing.borderRadiusSM),
                            ),
                            validator: _validateMobileNumber,
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // Aadhaar Document Upload
                          OutlinedButton.icon(
                            onPressed: () => _pickPdfDocument(true),
                            icon: const Icon(Icons.upload_file),
                            label: Text(_aadharDoc != null
                                ? 'Aadhaar: ${_aadharDoc!.path.split('/').last.split('\\').last}'
                                : 'Upload Aadhaar Card (PDF) *'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              side: BorderSide(color: _aadharDoc != null ? AppColors.primary : AppColors.border),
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
                              side: BorderSide(color: _passbookDoc != null ? AppColors.primary : AppColors.border),
                              alignment: Alignment.centerLeft,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // Password
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              labelText: 'Password', hintText: 'Enter your password', prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(icon: Icon(_obscurePassword ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => _obscurePassword = !_obscurePassword)),
                              border: OutlineInputBorder(borderRadius: AppSpacing.borderRadiusSM),
                            ),
                            validator: _validatePassword,
                          ),
                          const SizedBox(height: AppSpacing.md),

                          // Confirm Password
                          TextFormField(
                            controller: _confirmPasswordController,
                            obscureText: _obscureConfirmPassword,
                            decoration: InputDecoration(
                              labelText: 'Confirm Password', hintText: 'Re-enter your password', prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(icon: Icon(_obscureConfirmPassword ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword)),
                              border: OutlineInputBorder(borderRadius: AppSpacing.borderRadiusSM),
                            ),
                            validator: _validateConfirmPassword,
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          // Register Button
                          ElevatedButton(
                            onPressed: _isLoading ? null : _register,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.textOnPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusSM),
                            ),
                            child: _isLoading
                                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation<Color>(Colors.white)))
                                : Text('Register', style: AppStyles.buttonText),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: AppSpacing.md),

              TextButton(
                onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
                child: const Text('Back to Login'),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// TAB 2: Government Official Registration (new streamlined form)
// ═══════════════════════════════════════════════════════════════════

class _OfficialRegistrationTab extends StatefulWidget {
  const _OfficialRegistrationTab();

  @override
  State<_OfficialRegistrationTab> createState() =>
      _OfficialRegistrationTabState();
}

class _OfficialRegistrationTabState extends State<_OfficialRegistrationTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _nameController = TextEditingController();
  final _officeController = TextEditingController();
  final _mobileController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // State
  String _selectedCountryCode = Constants.defaultCountryCode;
  String? _selectedDesignation;
  bool _isMobileVerified = false;
  bool _isOtpSent = false;
  bool _isLoadingOtp = false;
  bool _isVerifyingOtp = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  int _resendTimer = 0;
  Timer? _timer;

  final List<String> _countryCodes = ['+91', '+1', '+44', '+61', '+81', '+86'];

  @override
  void dispose() {
    _timer?.cancel();
    _nameController.dispose();
    _officeController.dispose();
    _mobileController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer = 30;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendTimer == 0) {
        timer.cancel();
      } else {
        setState(() => _resendTimer--);
      }
    });
  }

  Future<void> _sendMobileOtp() async {
    final mobile = _mobileController.text.trim();
    if (mobile.isEmpty || mobile.length < 10) {
      ToastService.showError(context, 'Please enter a valid mobile number');
      return;
    }

    setState(() => _isLoadingOtp = true);

    try {
      final identifier = Msg91OtpService.buildIdentifier(
        _selectedCountryCode,
        mobile,
      );
      final result = await Msg91OtpService.sendOtp(identifier);
      if (mounted) {
        if (result['success'] == true) {
          setState(() => _isOtpSent = true);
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
        ToastService.showError(
          context,
          e.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingOtp = false);
    }
  }

  Future<void> _resendMobileOtp() async {
    final mobile = _mobileController.text.trim();
    setState(() => _isLoadingOtp = true);

    try {
      final identifier = Msg91OtpService.buildIdentifier(
        _selectedCountryCode,
        mobile,
      );
      final result = await Msg91OtpService.resendOtp(identifier);
      if (mounted) {
        if (result['success'] == true) {
          _startResendTimer();
          ToastService.showSuccess(context, 'OTP resent successfully!');
        } else {
          ToastService.showError(
            context,
            result['message'] as String? ?? 'Failed to resend OTP',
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
      if (mounted) setState(() => _isLoadingOtp = false);
    }
  }

  Future<void> _verifyMobileOtp() async {
    final mobile = _mobileController.text.trim();
    final otp = _otpController.text.trim();

    if (otp.length != 6) {
      ToastService.showError(context, 'Please enter a valid 6-digit OTP');
      return;
    }

    setState(() => _isVerifyingOtp = true);

    try {
      final identifier = Msg91OtpService.buildIdentifier(
        _selectedCountryCode,
        mobile,
      );
      final result = await Msg91OtpService.verifyOtp(identifier, otp);
      if (mounted) {
        if (result['success'] == true) {
          setState(() {
            _isMobileVerified = true;
            _isOtpSent = false;
          });
          ToastService.showSuccess(context, 'Mobile verified successfully!');
        } else {
          ToastService.showError(
            context,
            result['message'] as String? ?? 'Invalid OTP',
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
      if (mounted) setState(() => _isVerifyingOtp = false);
    }
  }

  Future<void> _registerOfficial() async {
    if (!_isMobileVerified) {
      ToastService.showError(context, 'Please verify your mobile number first');
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final success = await authProvider.registerOfficial(
        fullName: _nameController.text.trim(),
        designation: _selectedDesignation!,
        office: _officeController.text.trim(),
        countryCode: _selectedCountryCode,
        mobileNumber: _mobileController.text.trim(),
        password: _passwordController.text,
      );

      if (mounted) {
        if (success) {
          ToastService.showSuccess(context, 'Registration successful!');
          // Auto-login: navigate to dashboard
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const WorkerDashboard()),
            (route) => false,
          );
        } else {
          ToastService.showError(
            context,
            authProvider.errorMessage ?? 'Registration failed',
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
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: AppSpacing.paddingLG,
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppSpacing.md),
              Text('Official Registration',
                  style: AppStyles.heading1, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.sm),
              Text('For Government Engineering Officials',
                  style: AppStyles.bodyTextSecondary,
                  textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.xl),

              // Name
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Full Name *',
                  hintText: 'Enter your full name',
                  prefixIcon: const Icon(Icons.person_outline),
                  border: OutlineInputBorder(
                      borderRadius: AppSpacing.borderRadiusSM),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Name is required';
                  }
                  if (value.trim().length < 2) {
                    return 'Name must be at least 2 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),

              // Designation Dropdown
              DropdownButtonFormField<String>(
                value: _selectedDesignation,
                decoration: InputDecoration(
                  labelText: 'Designation *',
                  prefixIcon: const Icon(Icons.badge_outlined),
                  border: OutlineInputBorder(
                      borderRadius: AppSpacing.borderRadiusSM),
                ),
                items: Constants.engineeringDesignations.map((d) {
                  return DropdownMenuItem(
                    value: d,
                    child: Text(
                        '${d.toUpperCase()} — ${Constants.designationLabels[d]}'),
                  );
                }).toList(),
                onChanged: (value) =>
                    setState(() => _selectedDesignation = value),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please select a designation';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),

              // Office
              TextFormField(
                controller: _officeController,
                decoration: InputDecoration(
                  labelText: 'Office / Department',
                  hintText: 'e.g. PWD Division-II',
                  prefixIcon: const Icon(Icons.business_outlined),
                  border: OutlineInputBorder(
                      borderRadius: AppSpacing.borderRadiusSM),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Country Code & Mobile Number with OTP
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 100,
                    child: DropdownButtonFormField<String>(
                      value: _selectedCountryCode,
                      decoration: InputDecoration(
                        labelText: 'Code',
                        border: OutlineInputBorder(
                            borderRadius: AppSpacing.borderRadiusSM),
                      ),
                      items: _countryCodes
                          .map((code) => DropdownMenuItem(
                              value: code, child: Text(code)))
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _selectedCountryCode = value!),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextFormField(
                      controller: _mobileController,
                      enabled: !_isMobileVerified,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [MobileNumberInputFormatter()],
                      maxLength: 10,
                      decoration: InputDecoration(
                        labelText: 'Mobile Number *',
                        hintText: 'Enter 10-digit number',
                        prefixIcon: const Icon(Icons.phone),
                        counterText: '',
                        border: OutlineInputBorder(
                            borderRadius: AppSpacing.borderRadiusSM),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Mobile number is required';
                        }
                        if (!RegExp(r'^[0-9]+$').hasMatch(value)) {
                          return 'Only digits allowed';
                        }
                        if (value.length < 10) return 'Min 10 digits';
                        return null;
                      },
                    ),
                  ),
                  if (_isMobileVerified)
                    const Padding(
                      padding: EdgeInsets.only(left: AppSpacing.sm, top: 16),
                      child: Icon(Icons.check_circle,
                          color: Colors.green, size: 28),
                    )
                  else if (!_isOtpSent)
                    Padding(
                      padding: const EdgeInsets.only(left: AppSpacing.sm),
                      child: SizedBox(
                        height: 56,
                        child: ElevatedButton(
                          onPressed: _isLoadingOtp ? null : _sendMobileOtp,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.textOnPrimary,
                            shape: RoundedRectangleBorder(
                                borderRadius: AppSpacing.borderRadiusSM),
                          ),
                          child: _isLoadingOtp
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor:
                                          AlwaysStoppedAnimation<Color>(
                                              Colors.white)))
                              : const Text('Send OTP'),
                        ),
                      ),
                    ),
                ],
              ),

              // OTP Field
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                child: _isOtpSent && !_isMobileVerified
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
                                        borderRadius:
                                            AppSpacing.borderRadiusSM),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              SizedBox(
                                height: 56,
                                child: ElevatedButton(
                                  onPressed: _isVerifyingOtp
                                      ? null
                                      : _verifyMobileOtp,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: AppColors.textOnPrimary,
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            AppSpacing.borderRadiusSM),
                                  ),
                                  child: _isVerifyingOtp
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                      Colors.white)))
                                      : const Text('Verify'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('OTP sent to your mobile',
                                  style: AppStyles.caption
                                      .copyWith(color: AppColors.primary)),
                              TextButton(
                                onPressed:
                                    _resendTimer == 0 && !_isLoadingOtp
                                        ? _resendMobileOtp
                                        : null,
                                style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap),
                                child: Text(
                                  _resendTimer > 0
                                      ? 'Resend in ${_resendTimer}s'
                                      : 'Resend OTP',
                                  style: AppStyles.caption.copyWith(
                                      color: _resendTimer == 0
                                          ? AppColors.primary
                                          : AppColors.textSecondary,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: AppSpacing.md),

              // Password
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: 'Password *',
                  hintText: 'Enter your password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscurePassword
                        ? Icons.visibility
                        : Icons.visibility_off),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  border: OutlineInputBorder(
                      borderRadius: AppSpacing.borderRadiusSM),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Password is required';
                  }
                  if (value.length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),

              // Confirm Password
              TextFormField(
                controller: _confirmPasswordController,
                obscureText: _obscureConfirmPassword,
                decoration: InputDecoration(
                  labelText: 'Confirm Password *',
                  hintText: 'Re-enter your password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_obscureConfirmPassword
                        ? Icons.visibility
                        : Icons.visibility_off),
                    onPressed: () => setState(() =>
                        _obscureConfirmPassword = !_obscureConfirmPassword),
                  ),
                  border: OutlineInputBorder(
                      borderRadius: AppSpacing.borderRadiusSM),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please confirm your password';
                  }
                  if (value != _passwordController.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              // Register Button
              ElevatedButton(
                onPressed:
                    (!_isMobileVerified || _isLoading) ? null : _registerOfficial,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.textOnPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: AppSpacing.borderRadiusSM),
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white)))
                    : Text('Register & Login', style: AppStyles.buttonText),
              ),
              const SizedBox(height: AppSpacing.md),

              TextButton(
                onPressed:
                    _isLoading ? null : () => Navigator.of(context).pop(),
                child: const Text('Back to Login'),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
          ),
        ),
      ),
    );
  }
}
