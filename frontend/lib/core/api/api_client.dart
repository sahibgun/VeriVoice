import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

class ApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;

  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
  });

  @override
  String toString() => message;
}

class VeriVoiceApiClient {
  final String baseUrl;
  final http.Client _http;
  String? token;

  VeriVoiceApiClient({
    String? baseUrl,
    http.Client? httpClient,
  })  : baseUrl = baseUrl ?? _resolveDefaultBaseUrl(),
        _http = httpClient ?? http.Client();

  static String _resolveDefaultBaseUrl() {
    const envUrl = String.fromEnvironment('VERIVOICE_API_URL');
    if (envUrl.isNotEmpty) return envUrl;
    // In browser production deployments, automatically use the current origin
    try {
      final loc = Uri.base;
      if (loc.scheme.startsWith('http')) {
        return loc.origin;
      }
    } catch (_) {}
    return 'http://localhost:8080';
  }

  String get wsBaseUrl {
    if (baseUrl.startsWith('https://')) {
      return baseUrl.replaceFirst('https://', 'wss://');
    }
    return baseUrl.replaceFirst('http://', 'ws://');
  }

  Map<String, String> _headers() {
    final map = <String, String>{'Content-Type': 'application/json'};
    if (token != null && token!.isNotEmpty) {
      map['Authorization'] = 'Bearer $token';
    }
    return map;
  }

  Future<Map<String, dynamic>> get(String path) async {
    final res = await _http.get(Uri.parse('$baseUrl$path'), headers: _headers());
    return _handle(res);
  }

  Future<Map<String, dynamic>> post(
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final res = await _http.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: jsonEncode(body ?? {}),
    );
    return _handle(res);
  }

  Future<Map<String, dynamic>> put(
    String path,
    Map<String, dynamic> body,
  ) async {
    final res = await _http.put(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: jsonEncode(body),
    );
    return _handle(res);
  }

  Future<Map<String, dynamic>> delete(String path) async {
    final res = await _http.delete(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
    );
    return _handle(res);
  }

  WebSocketChannel connectVoiceSocket() {
    final uri = Uri.parse('$wsBaseUrl/ws/voice?token=${token ?? ''}&platform=flutter');
    return WebSocketChannel.connect(uri);
  }

  WebSocketChannel connectLiveSocket({String? voice}) {
    final voiceParam = voice != null ? '&voice=${Uri.encodeComponent(voice)}' : '';
    final uri = Uri.parse('$wsBaseUrl/ws/live?token=${token ?? ''}&platform=flutter$voiceParam');
    return WebSocketChannel.connect(uri);
  }

  Future<Map<String, dynamic>> getLiveConfig() async {
    return get('/api/live/config');
  }

  Future<Map<String, dynamic>> mintLiveToken({String? voice}) async {
    return post('/api/live/token', {
      if (voice != null) 'voice': voice,
    });
  }

  Map<String, dynamic> _handle(http.Response res) {
    final decoded = res.body.isNotEmpty
        ? jsonDecode(res.body) as Map<String, dynamic>
        : <String, dynamic>{};
    if (res.statusCode >= 200 && res.statusCode < 300) {
      return decoded;
    }
    throw ApiException(
      statusCode: res.statusCode,
      code: (decoded['error'] as String?) ?? 'HTTP_${res.statusCode}',
      message: (decoded['message'] as String?) ??
          (decoded['error'] as String?) ??
          'Request failed (${res.statusCode})',
    );
  }
}
