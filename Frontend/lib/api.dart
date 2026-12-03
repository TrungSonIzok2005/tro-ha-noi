import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef Json = Map<String, dynamic>;

class ApiException implements Exception {
  final String message;
  final int status;
  const ApiException(this.message, [this.status = 0]);
  @override
  String toString() => message;
}

class Api {
  String baseUrl;
  String? token;
  VoidCallback? onUnauthorized;
  final http.Client client;
  Api(this.baseUrl, {http.Client? client}) : client = client ?? http.Client();
  // Render Free may take about a minute to wake after an idle period.
  Duration get requestTimeout => Duration(
    seconds: Uri.tryParse(baseUrl)?.host.endsWith('.onrender.com') == true
        ? 90
        : 20,
  );
  Future<dynamic> call(String method, String path, [Json? body]) async {
    try {
      final req = http.Request(method, Uri.parse('$baseUrl$path'));
      req.headers['Content-Type'] = 'application/json; charset=utf-8';
      if (token != null) req.headers['Authorization'] = 'Bearer $token';
      if (body != null) req.body = jsonEncode(body);
      final response = await (() async => http.Response.fromStream(
        await client.send(req),
      ))().timeout(requestTimeout);
      final dynamic payload;
      try {
        payload = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        throw const ApiException(
          'Máy chủ trả về dữ liệu không hợp lệ. Kiểm tra địa chỉ API.',
        );
      }
      if (response.statusCode >= 400) {
        if (response.statusCode == 401 && token != null) onUnauthorized?.call();
        throw ApiException(
          payload is Map
              ? payload['error'] as String? ?? 'Yêu cầu thất bại.'
              : 'Yêu cầu thất bại.',
          response.statusCode,
        );
      }
      return payload;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException('Máy chủ phản hồi quá lâu. Vui lòng thử lại.');
    } catch (_) {
      throw const ApiException(
        'Không kết nối được máy chủ. Kiểm tra địa chỉ API, mạng và máy chủ đang chạy.',
      );
    }
  }

  Future<List<Json>> list(String path) async =>
      (await call('GET', path) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
}

class Session extends ChangeNotifier {
  final Api api;
  final FlutterSecureStorage storage;
  Json? user;
  String? error;
  bool loading = true;
  Session({Api? api, FlutterSecureStorage? storage})
    : api = api ?? Api(defaultUrl),
      storage = storage ?? const FlutterSecureStorage() {
    this.api.onUnauthorized = expire;
  }
  static String get defaultUrl {
    const configured = String.fromEnvironment('API_URL');
    if (configured.isNotEmpty) return configured;
    if (kReleaseMode) return '';
    return defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:8000'
        : 'http://127.0.0.1:8000';
  }

  String get role => user?['role'] as String? ?? '';
  String get userId => user?['id'] as String? ?? '';
  String get tokenKey => 'session:${api.baseUrl}';
  Future<void> initialize() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      api.baseUrl = prefs.getString('api_url') ?? api.baseUrl;
      validateUrl(api.baseUrl);
      api.token = await storage.read(key: tokenKey);
      if (api.token != null) {
        user = Map<String, dynamic>.from(await api.call('GET', '/me') as Map);
      }
    } catch (e) {
      if (e is! ApiException || e.status != 401) error = e.toString();
    }
    loading = false;
    notifyListeners();
  }

  static void validateUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.host.isEmpty ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.userInfo.isNotEmpty ||
        (kReleaseMode && uri.scheme != 'https')) {
      throw const ApiException(
        'Nhập URL máy chủ hợp lệ. Bản phát hành yêu cầu HTTPS.',
      );
    }
  }

  Future<void> configure(String value) async {
    value = value.trim().replaceAll(RegExp(r'/+$'), '');
    validateUrl(value);
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString('api_url', value)) {
      throw const ApiException('Không lưu được địa chỉ máy chủ.');
    }
    api.baseUrl = value;
    api.token = null;
    user = null;
    error = null;
    notifyListeners();
  }

  Future<void> authenticate(bool register, Json payload) async {
    final result =
        await api.call(
              'POST',
              register ? '/auth/register' : '/auth/login',
              payload,
            )
            as Map;
    api.token = result['token'] as String;
    try {
      await storage.write(key: tokenKey, value: api.token);
    } catch (_) {
      try {
        await api.call('POST', '/auth/logout');
      } catch (_) {}
      api.token = null;
      throw const ApiException(
        'Không lưu được phiên đăng nhập an toàn trên thiết bị.',
      );
    }
    user = Map<String, dynamic>.from(result['user'] as Map);
    error = null;
    notifyListeners();
  }

  void expire() {
    api.token = null;
    user = null;
    unawaited(storage.delete(key: tokenKey).catchError((_) {}));
    notifyListeners();
  }

  Future<void> logout() async {
    await api.call('POST', '/auth/logout');
    await storage.delete(key: tokenKey);
    api.token = null;
    user = null;
    notifyListeners();
  }

  Future<void> updateProfile(Json payload) async {
    user = Map<String, dynamic>.from(
      await api.call('PUT', '/me', payload) as Map,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    api.client.close();
    super.dispose();
  }
}

String roleName(String role) => switch (role) {
  'tenant' => 'Sinh viên / Người lao động',
  'landlord' => 'Chủ trọ',
  'admin' => 'Quản trị viên',
  _ => role,
};
String stateName(String state) => switch (state) {
  'pending' => 'Chờ duyệt / xác nhận',
  'approved' => 'Đã duyệt',
  'rejected' => 'Từ chối',
  'hidden' => 'Đã ẩn',
  'confirmed' => 'Đã xác nhận',
  'cancelled' => 'Đã hủy',
  'completed' => 'Đã xem phòng',
  'open' => 'Đang xử lý',
  'resolved' => 'Đã xử lý',
  _ => state,
};
