import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int statusCode;
  ApiException(this.message, [this.statusCode = 400]);
  @override
  String toString() => message;
}

class BuyerApiClient {
  static const String defaultBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://nisfddugu.in/api/v1',
  );

  final String baseUrl;
  String? accessToken;
  String? refreshToken;
  Map<String, dynamic>? currentUser;

  BuyerApiClient({this.baseUrl = defaultBaseUrl});

  Map<String, String> _headers() => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (accessToken != null && accessToken!.isNotEmpty)
          'Authorization': 'Bearer $accessToken',
      };

  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    var res = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 20));
    if (res.statusCode == 401 && await _tryRefresh()) {
      res = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 20));
    }
    return _decode(res);
  }

  Future<dynamic> getRaw(String path, {Map<String, String>? query}) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    var res = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 20));
    if (res.statusCode == 401 && await _tryRefresh()) {
      res = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 20));
    }
    return _decodeMap(res);
  }

  Future<dynamic> post(String path, Map<String, dynamic> body) async {
    final uri = Uri.parse('$baseUrl$path');
    var res = await http
        .post(uri, headers: _headers(), body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 401 && !path.startsWith('/auth/') && await _tryRefresh()) {
      res = await http
          .post(uri, headers: _headers(), body: jsonEncode(body))
          .timeout(const Duration(seconds: 20));
    }
    return _decode(res);
  }

  Future<dynamic> patch(String path, Map<String, dynamic> body) async {
    final uri = Uri.parse('$baseUrl$path');
    var res = await http
        .patch(uri, headers: _headers(), body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 401 && await _tryRefresh()) {
      res = await http
          .patch(uri, headers: _headers(), body: jsonEncode(body))
          .timeout(const Duration(seconds: 20));
    }
    return _decode(res);
  }

  Future<dynamic> delete(String path) async {
    final uri = Uri.parse('$baseUrl$path');
    var res = await http.delete(uri, headers: _headers()).timeout(const Duration(seconds: 20));
    if (res.statusCode == 401 && await _tryRefresh()) {
      res = await http.delete(uri, headers: _headers()).timeout(const Duration(seconds: 20));
    }
    return _decode(res);
  }

  Future<void> logout() async {
    try {
      if (accessToken != null) {
        await post('/auth/logout', {if (refreshToken != null) 'refreshToken': refreshToken});
      }
    } catch (_) {
    } finally {
      accessToken = null;
      refreshToken = null;
      currentUser = null;
    }
  }

  Future<bool> _tryRefresh() async {
    if (refreshToken == null || refreshToken!.isEmpty) return false;
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/auth/refresh'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refreshToken': refreshToken}),
      );
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final newTok = (json['data'] as Map<String, dynamic>?)?['accessToken']?.toString();
        if (newTok != null && newTok.isNotEmpty) {
          accessToken = newTok;
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Map<String, dynamic> _decodeMap(http.Response res) {
    dynamic decoded;
    try {
      decoded = jsonDecode(res.body);
    } catch (_) {
      throw ApiException('Server returned invalid response (${res.statusCode})', res.statusCode);
    }
    if (decoded is! Map<String, dynamic>) {
      throw ApiException('Unexpected response format', res.statusCode);
    }
    if (res.statusCode >= 400 || decoded['success'] == false) {
      final err = decoded['error'] as Map<String, dynamic>?;
      throw ApiException(err?['message']?.toString() ?? 'Request failed', res.statusCode);
    }
    return decoded;
  }

  dynamic _decode(http.Response res) => _decodeMap(res)['data'];
}
