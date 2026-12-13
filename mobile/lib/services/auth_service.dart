import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';

class RepProfile {
  final int id;
  final String username;
  final String fullName;
  final String role;
  final String territory;
  final String phone;
  final bool isOfflineMode;

  const RepProfile({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    this.territory = '',
    this.phone = '',
    this.isOfflineMode = false,
  });

  factory RepProfile.fromJson(Map<String, dynamic> json) {
    return RepProfile(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? '').toString(),
      fullName: (json['full_name'] ?? json['username'] ?? 'مندوب المبيعات').toString(),
      role: (json['role'] ?? 'rep').toString(),
      territory: (json['territory'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      isOfflineMode: json['is_offline_mode'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'full_name': fullName,
        'role': role,
        'territory': territory,
        'phone': phone,
        'is_offline_mode': isOfflineMode,
      };
}

/// Manages JWT login, token persistence, automatic refresh, and offline demo mode.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  static const _kAccessToken = 'wea_jwt_access';
  static const _kRefreshToken = 'wea_jwt_refresh';
  static const _kUserProfile = 'wea_user_profile';

  RepProfile? _currentUser;
  RepProfile? get currentUser => _currentUser;

  Future<RepProfile?> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kUserProfile);
    if (raw == null || raw.isEmpty) return null;
    try {
      _currentUser = RepProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      return _currentUser;
    } catch (_) {
      return null;
    }
  }

  Future<String?> getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kAccessToken);
  }

  Future<bool> hasServerSession() async {
    final token = await getAccessToken();
    return token != null && token.isNotEmpty && !(_currentUser?.isOfflineMode ?? false);
  }

  Future<RepProfile> login({
    required String username,
    required String password,
    String? baseUrl,
  }) async {
    if (baseUrl != null && baseUrl.trim().isNotEmpty) {
      await ApiConfig.setBaseUrl(baseUrl);
    }
    final apiBase = await ApiConfig.getBaseUrl();
    final uri = Uri.parse('$apiBase/api/auth/login/');
    final response = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'username': username.trim(), 'password': password}),
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      String msg = 'بيانات الدخول غير صحيحة';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['detail'] != null) {
          msg = decoded['detail'].toString();
        }
      } catch (_) {}
      throw Exception(msg);
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final access = data['access']?.toString() ?? '';
    final refresh = data['refresh']?.toString() ?? '';
    final userJson = (data['user'] as Map<String, dynamic>?) ?? {'username': username};
    final profile = RepProfile.fromJson(userJson);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAccessToken, access);
    await prefs.setString(_kRefreshToken, refresh);
    await prefs.setString(_kUserProfile, jsonEncode(profile.toJson()));
    _currentUser = profile;
    return profile;
  }

  Future<RepProfile> continueOfflineDemo() async {
    const profile = RepProfile(
      id: 0,
      username: 'rep_offline',
      fullName: 'مندوب المبيعات (وضع محلي)',
      role: 'rep',
      territory: 'القاهرة الكبرى',
      isOfflineMode: true,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAccessToken);
    await prefs.remove(_kRefreshToken);
    await prefs.setString(_kUserProfile, jsonEncode(profile.toJson()));
    _currentUser = profile;
    return profile;
  }

  Future<bool> refreshAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    final refresh = prefs.getString(_kRefreshToken);
    if (refresh == null || refresh.isEmpty) return false;

    final apiBase = await ApiConfig.getBaseUrl();
    try {
      final response = await http
          .post(
            Uri.parse('$apiBase/api/auth/refresh/'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh': refresh}),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final newAccess = data['access']?.toString();
        if (newAccess != null && newAccess.isNotEmpty) {
          await prefs.setString(_kAccessToken, newAccess);
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  /// Sends an authenticated HTTP request with automatic JWT refresh on 401.
  Future<http.Response> authenticatedRequest(
    String method,
    String path, {
    Object? body,
  }) async {
    final apiBase = await ApiConfig.getBaseUrl();
    final uri = Uri.parse('$apiBase$path');

    Future<http.Response> execute(String? token) {
      final headers = <String, String>{
        'Content-Type': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };
      final encodedBody = body == null ? null : jsonEncode(body);
      switch (method.toUpperCase()) {
        case 'POST':
          return http.post(uri, headers: headers, body: encodedBody).timeout(const Duration(seconds: 15));
        case 'PATCH':
          return http.patch(uri, headers: headers, body: encodedBody).timeout(const Duration(seconds: 15));
        case 'PUT':
          return http.put(uri, headers: headers, body: encodedBody).timeout(const Duration(seconds: 15));
        case 'DELETE':
          return http.delete(uri, headers: headers).timeout(const Duration(seconds: 15));
        default:
          return http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
      }
    }

    final token = await getAccessToken();
    var response = await execute(token);
    if (response.statusCode == 401) {
      final refreshed = await refreshAccessToken();
      if (refreshed) {
        final newToken = await getAccessToken();
        response = await execute(newToken);
      }
    }
    return response;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAccessToken);
    await prefs.remove(_kRefreshToken);
    await prefs.remove(_kUserProfile);
    _currentUser = null;
  }
}
