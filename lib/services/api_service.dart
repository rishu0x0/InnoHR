import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../utils/constants.dart';

/// Custom exception for API errors with error code support
class ApiException implements Exception {
  final String message;
  final String? code;
  final int statusCode;

  const ApiException({
    required this.message,
    this.code,
    required this.statusCode,
  });

  @override
  String toString() => message;
}

// API service for HTTP requests
class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal() {
    // Initialize HTTP client with custom socket config
    _initializeHttpClient();
  }

  late http.Client _httpClient;
  String? _token;
  void Function()? _onDeviceInactive;

  // Initialize HTTP client with proper connection handling
  void _initializeHttpClient() {
    _httpClient = http.Client();
  }

  // Clear HTTP connection cache - call this when network issues occur
  void clearConnectionCache() {
    print('🔄 Clearing HTTP connection cache...');
    _httpClient.close();
    _initializeHttpClient();
    print('✅ HTTP connection cache cleared');
  }

  // Set authentication token
  void setToken(String? token) {
    _token = token;
  }

  // Register callback for device inactive (session invalidated on other device)
  void setDeviceInactiveCallback(void Function() callback) {
    _onDeviceInactive = callback;
  }

  // Get base URL
  String get baseUrl => Constants.baseUrl;

  // Get headers with authentication
  Map<String, String> get _headers {
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (_token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }

    return headers;
  }

  // GET request
  Future<Map<String, dynamic>> get(String endpoint) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      print('API GET Request: $url'); // Debug log
      
      final response = await _httpClient.get(
        url,
        headers: _headers,
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          clearConnectionCache();
          throw Exception('Request timeout. Please check your internet connection.');
        },
      );

      print('API Response Status: ${response.statusCode}'); // Debug log
      return _handleResponse(response);
    } on http.ClientException catch (e) {
      print('Network Error: $e'); // Debug log
      clearConnectionCache();
      throw Exception('Cannot connect to server. Please check:\n1. Backend server is running\n2. Your device and computer are on the same network\n3. IP address is correct: $baseUrl');
    } catch (e) {
      print('Error: $e'); // Debug log
      if (e.toString().contains('Failed host lookup') || 
          e.toString().contains('Network is unreachable')) {
        clearConnectionCache();
        throw Exception('Cannot reach server at $baseUrl\nPlease check your network connection.');
      }
      throw Exception('Network error: $e');
    }
  }

  // POST request
  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      print('API POST Request: $url'); // Debug log
      print('API POST Body: $body'); // Debug log
      
      final response = await _httpClient.post(
        url,
        headers: _headers,
        body: jsonEncode(body),
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          clearConnectionCache();
          throw Exception('Request timeout. Please check your internet connection.');
        },
      );

      print('API Response Status: ${response.statusCode}'); // Debug log
      print('API Response Body: ${response.body}'); // Debug log
      return _handleResponse(response);
    } on http.ClientException catch (e) {
      print('Network Error: $e'); // Debug log
      clearConnectionCache();
      throw Exception('Cannot connect to server. Please check:\n1. Backend server is running\n2. Your device and computer are on the same network\n3. IP address is correct: $baseUrl');
    } catch (e) {
      print('Error: $e'); // Debug log
      if (e.toString().contains('Failed host lookup') || 
          e.toString().contains('Network is unreachable')) {
        clearConnectionCache();
        throw Exception('Cannot reach server at $baseUrl\nPlease check your network connection.');
      }
      throw Exception('Network error: $e');
    }
  }

  // PATCH request
  Future<Map<String, dynamic>> patch(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      print('API PATCH Request: $url'); // Debug log
      
      final response = await _httpClient.patch(
        url,
        headers: _headers,
        body: jsonEncode(body),
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          clearConnectionCache();
          throw Exception('Request timeout. Please check your internet connection.');
        },
      );

      print('API Response Status: ${response.statusCode}'); // Debug log
      return _handleResponse(response);
    } on http.ClientException catch (e) {
      print('Network Error: $e'); // Debug log
      clearConnectionCache();
      throw Exception('Cannot connect to server. Please check:\\n1. Backend server is running\\n2. Your device and computer are on the same network\\n3. IP address is correct: $baseUrl');
    } catch (e) {
      print('Error: $e'); // Debug log
      if (e.toString().contains('Failed host lookup') || 
          e.toString().contains('Network is unreachable')) {
        clearConnectionCache();
        throw Exception('Cannot reach server at $baseUrl\\nPlease check your network connection.');
      }
      throw Exception('Network error: $e');
    }
  }

  // DELETE request
  Future<Map<String, dynamic>> delete(String endpoint) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      print('API DELETE Request: $url'); // Debug log
      
      final response = await _httpClient.delete(
        url,
        headers: _headers,
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          clearConnectionCache();
          throw Exception('Request timeout. Please check your internet connection.');
        },
      );

      print('API Response Status: ${response.statusCode}'); // Debug log
      return _handleResponse(response);
    } on http.ClientException catch (e) {
      print('Network Error: $e'); // Debug log
      clearConnectionCache();
      throw Exception('Cannot connect to server. Please check:\n1. Backend server is running\n2. Your device and computer are on the same network\n3. IP address is correct: $baseUrl');
    } catch (e) {
      print('Error: $e'); // Debug log
      if (e.toString().contains('Failed host lookup') || 
          e.toString().contains('Network is unreachable')) {
        clearConnectionCache();
        throw Exception('Cannot reach server at $baseUrl\nPlease check your network connection.');
      }
      throw Exception('Network error: $e');
    }
  }

  // POST request with multipart/form-data (for file uploads)
  Future<Map<String, dynamic>> postMultipart(
    String endpoint,
    Map<String, String> fields,
    Map<String, String> files,
  ) async {
    try {
      final url = Uri.parse('$baseUrl$endpoint');
      print('API POST Multipart Request: $url'); // Debug log
      
      final request = http.MultipartRequest('POST', url);
      
      // Add authorization header if token exists
      if (_token != null) {
        request.headers['Authorization'] = 'Bearer $_token';
      }
      
      // Add text fields
      request.fields.addAll(fields);
      
      // Add files safely avoiding OS level path locks and cache wipes
      for (final entry in files.entries) {
        final fieldName = entry.key;
        final filePath = entry.value;

        try {
          final file = File(filePath);
          if (!await file.exists()) {
             print('Warning: File does not exist at path: $filePath');
             continue;
          }

          final bytes = await file.readAsBytes();
          
          // Determine content type
          MediaType? contentType;
          if (fieldName == 'aadhar_card' || fieldName == 'passbook' || filePath.toLowerCase().endsWith('.pdf')) {
            contentType = MediaType('application', 'pdf');
          } else if (filePath.toLowerCase().endsWith('.png')) {
            contentType = MediaType('image', 'png');
          } else if (filePath.toLowerCase().endsWith('.jpg') || filePath.toLowerCase().endsWith('.jpeg')) {
            contentType = MediaType('image', 'jpeg');
          }

          final multipartFile = http.MultipartFile.fromBytes(
            fieldName,
            bytes,
            filename: filePath.split('/').last.split('\\').last,
            contentType: contentType,
          );
          request.files.add(multipartFile);
        } catch (e) {
          print('Error attaching file $fieldName: $e');
        }
      }
      
      print('API Multipart Fields: ${request.fields}'); // Debug log
      print('API Multipart Files: ${request.files.map((f) => f.field)}'); // Debug log
      
      final streamedResponse = await request.send().timeout(
        const Duration(seconds: 60),
        onTimeout: () {
          clearConnectionCache();
          throw Exception('Request timeout. Please check your internet connection.');
        },
      );
      
      final response = await http.Response.fromStream(streamedResponse);
      
      print('API Response Status: ${response.statusCode}'); // Debug log
      print('API Response Body: ${response.body}'); // Debug log
      
      return _handleResponse(response);
    } on http.ClientException catch (e) {
      print('Network Error: $e'); // Debug log
      clearConnectionCache();
      throw Exception('Cannot connect to server. Please check:\n1. Backend server is running\n2. Your device and computer are on the same network\n3. IP address is correct: $baseUrl');
    } catch (e) {
      print('Error: $e'); // Debug log
      if (e.toString().contains('Failed host lookup') || 
          e.toString().contains('Network is unreachable')) {
        clearConnectionCache();
        throw Exception('Cannot reach server at $baseUrl\nPlease check your network connection.');
      }
      throw Exception('Network error: $e');
    }
  }

  // Handle HTTP response
  Map<String, dynamic> _handleResponse(http.Response response) {
    final statusCode = response.statusCode;

    try {
      final responseBody = jsonDecode(response.body) as Map<String, dynamic>;

      if (statusCode >= 200 && statusCode < 300) {
        return responseBody;
      } else {
        final errorMessage = responseBody['message'] as String? ??
            'An error occurred. Please try again.';
        final errorCode = responseBody['error_code'] as String?;

        // Trigger callback for device inactive errors
        if (statusCode == 401 && errorCode == 'DEVICE_INACTIVE') {
          _onDeviceInactive?.call();
        }

        throw ApiException(
          message: errorMessage,
          code: errorCode,
          statusCode: statusCode,
        );
      }
    } catch (e) {
      // If JSON parsing fails, throw ApiException
      if (e is FormatException) {
        throw ApiException(
          message: 'Invalid response from server. Status: $statusCode',
          statusCode: statusCode,
        );
      }
      rethrow;
    }
  }
}
