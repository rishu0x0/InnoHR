import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:camera/camera.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../../../providers/auth_provider.dart';
import '../../../services/attendance_service.dart';
import '../../../core/app_colors.dart';

class ProxyPunchActionScreen extends StatefulWidget {
  final String targetWorkerId;
  final String targetWorkerName;
  final String siteId;

  const ProxyPunchActionScreen({
    super.key,
    required this.targetWorkerId,
    required this.targetWorkerName,
    required this.siteId,
  });

  @override
  State<ProxyPunchActionScreen> createState() => _ProxyPunchActionScreenState();
}

class _ProxyPunchActionScreenState extends State<ProxyPunchActionScreen> {
  final AttendanceService _attendanceService = AttendanceService();
  
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  
  bool _isCameraInitialized = false;
  bool _isCapturing = false;
  bool _isLoadingLocation = false;
  bool _isUploading = false;
  bool _isFetchingStatus = true;
  
  File? _capturedImage;
  Position? _currentPosition;
  String? _errorMessage;
  
  // Status flags
  bool _hasPunchedInToday = false;
  bool _hasPunchedOutToday = false;
  
  @override
  void initState() {
    super.initState();
    _fetchWorkerStatus();
    _initializeCamera();
    _getCurrentLocation();
  }

  Future<void> _fetchWorkerStatus() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;
      if (token == null) return;

      final result = await _attendanceService.getProxyTodayStatus(
        token: token,
        targetWorkerId: widget.targetWorkerId,
      );

      if (result['success'] == true && mounted) {
        final status = result['data'];
        setState(() {
          _hasPunchedInToday = status['has_punched_in'] ?? false;
          _hasPunchedOutToday = status['has_punched_out'] ?? false;
          _isFetchingStatus = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to load worker status: $e';
          _isFetchingStatus = false;
        });
      }
    }
  }

  Future<void> _initializeCamera() async {
    try {
      final cameraStatus = await Permission.camera.request();
      if (!cameraStatus.isGranted) {
        if (mounted) setState(() => _errorMessage = 'Camera permission required');
        return;
      }

      _cameras = await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) {
        if (mounted) setState(() => _errorMessage = 'No cameras available');
        return;
      }

      final backCamera = _cameras!.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => _cameras!.first,
      );

      _cameraController = CameraController(backCamera, ResolutionPreset.medium, enableAudio: false);
      await _cameraController!.initialize();
      
      if (mounted) setState(() => _isCameraInitialized = true);
    } catch (e) {
      if (mounted) setState(() => _errorMessage = 'Failed to initialize camera: $e');
    }
  }

  Future<void> _getCurrentLocation() async {
    if (mounted) setState(() { _isLoadingLocation = true; _errorMessage = null; });
    try {
      // Request location permission - use whenInUse for iOS
      PermissionStatus locationStatus;
      if (Platform.isIOS) {
        locationStatus = await Permission.locationWhenInUse.request();
      } else {
        locationStatus = await Permission.location.request();
      }
      
      if (!locationStatus.isGranted) {
        if (mounted) setState(() { _errorMessage = 'Location permission is required'; _isLoadingLocation = false; });
        return;
      }

      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) setState(() { _errorMessage = 'Location services are disabled.'; _isLoadingLocation = false; });
        return;
      }

      _currentPosition = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      if (mounted) setState(() => _isLoadingLocation = false);
    } catch (e) {
      if (mounted) setState(() { _errorMessage = 'Failed to get location: $e'; _isLoadingLocation = false; });
    }
  }

  Future<void> _capturePhoto() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) return;

    setState(() => _isCapturing = true);
    try {
      final image = await _cameraController!.takePicture();
      final directory = await getApplicationDocumentsDirectory();
      final filePath = path.join(directory.path, 'proxy_punch_${DateTime.now().millisecondsSinceEpoch}.jpg');
      final savedImage = await File(image.path).copy(filePath);
      
      setState(() {
        _capturedImage = savedImage;
        _isCapturing = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Failed to capture image: $e';
        _isCapturing = false;
      });
    }
  }

  Future<void> _submitProxyPunch() async {
    if (_capturedImage == null || _currentPosition == null) {
      setState(() => _errorMessage = 'Need both Photo and Location to proceed.');
      return;
    }

    setState(() => _isUploading = true);

    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final token = authProvider.token;
      
      if (token == null) throw Exception('Auth Token Missing');

      final isCurrentlyOnShift = _hasPunchedInToday && !_hasPunchedOutToday;
      Map<String, dynamic> response;

      if (isCurrentlyOnShift) {
        // Submit Punch OUT
        response = await _attendanceService.proxyPunchOut(
          targetWorkerId: widget.targetWorkerId,
          selfieFile: _capturedImage!,
          latitude: _currentPosition!.latitude,
          longitude: _currentPosition!.longitude,
          token: token,
        );
      } else {
        // Submit Punch IN
        response = await _attendanceService.proxyPunchIn(
          targetWorkerId: widget.targetWorkerId,
          siteId: widget.siteId,
          selfieFile: _capturedImage!,
          latitude: _currentPosition!.latitude,
          longitude: _currentPosition!.longitude,
          token: token,
        );
      }

      if (response['success'] == true && mounted) {
        Navigator.pop(context); // Go back to proxy list
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Proxy attendance successful for ${widget.targetWorkerName}'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll(RegExp(r'Exception:\s*'), '').replaceAll(RegExp(r'Error:\s*'), '').trim();
          _isUploading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    bool isCurrentlyOnShift = _hasPunchedInToday && !_hasPunchedOutToday;
    String actionNoun = isCurrentlyOnShift ? 'Punch Out' : 'Punch In';

    return Scaffold(
      appBar: AppBar(
        title: Text('Proxy $actionNoun'),
      ),
      body: _isFetchingStatus || _isUploading
          ? Center(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(_isUploading ? 'Uploading proxy attendance...' : 'Fetching worker status...'),
              ],
            ))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorMessage != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      color: AppColors.error.withValues(alpha: 0.1),
                      child: Text(_errorMessage!, style: const TextStyle(color: AppColors.error)),
                    ),
                  
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Proxy Action For:', style: TextStyle(color: Colors.grey)),
                          const SizedBox(height: 4),
                          Text(widget.targetWorkerName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          Divider(),
                          Row(
                            children: [
                              Icon(isCurrentlyOnShift ? Icons.logout : Icons.login, color: AppColors.primary),
                              const SizedBox(width: 8),
                              Text('Action: $actionNoun', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                            ],
                          )
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  if (_capturedImage == null)
                    _buildCameraPreview()
                  else
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.file(_capturedImage!, height: 400, width: double.infinity, fit: BoxFit.cover),
                    ),
                  
                  const SizedBox(height: 24),
                  if (_currentPosition == null)
                    const Text('Fetching Location...', textAlign: TextAlign.center)
                  else
                    Text('Location Acquired: ${_currentPosition!.latitude.toStringAsFixed(4)}, ${_currentPosition!.longitude.toStringAsFixed(4)}', textAlign: TextAlign.center),

                  const SizedBox(height: 24),

                  if (_capturedImage == null)
                    ElevatedButton.icon(
                      onPressed: _isCameraInitialized && !_isCapturing && _currentPosition != null ? _capturePhoto : null,
                      icon: const Icon(Icons.camera_alt),
                      label: Text('Capture Photo of ${widget.targetWorkerName}'),
                      style: ElevatedButton.styleFrom(padding: const EdgeInsets.all(16)),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _capturedImage = null),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retake Photo'),
                          style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(16)),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: _submitProxyPunch,
                          icon: const Icon(Icons.check),
                          label: Text('Submit Proxy $actionNoun'),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.all(16),
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.onPrimary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
          ),
    );
  }

  Widget _buildCameraPreview() {
    if (!_isCameraInitialized || _cameraController == null) {
      return Container(height: 400, color: Colors.black, child: const Center(child: CircularProgressIndicator(color: Colors.white)));
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(height: 400, child: CameraPreview(_cameraController!)),
    );
  }
}

