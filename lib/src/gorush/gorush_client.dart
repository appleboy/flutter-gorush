import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Minimal client for the gorush REST API.
class GorushClient {
  GorushClient({
    required String baseUrl,
    String? bearerToken,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
  }) : baseUri = Uri.parse(_normalize(baseUrl)),
       bearerToken = (bearerToken?.trim().isEmpty ?? true)
           ? null
           : bearerToken!.trim(),
       _http = httpClient ?? http.Client();

  final Uri baseUri;
  final String? bearerToken;
  final Duration timeout;
  final http.Client _http;

  static String _normalize(String url) {
    var u = url.trim();
    if (!u.contains('://')) u = 'http://$u';
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  Uri _uri(String path) => baseUri.replace(path: '${baseUri.path}$path');

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    if (bearerToken != null) 'Authorization': 'Bearer $bearerToken',
  };

  /// `GET /healthz`. Returns true when the server answers 200.
  Future<bool> health() async {
    final res = await _send(() => _http.get(_uri('/healthz')));
    return res.statusCode == 200;
  }

  /// `GET /version`. Returns the gorush version string.
  Future<String> version() async {
    final json = await _getJson('/version');
    return json['version'] as String? ?? '';
  }

  /// `GET /api/stat/app`. Requires the `read` scope when auth is enabled.
  Future<AppStats> appStats() async =>
      AppStats.fromJson(await _getJson('/api/stat/app'));

  /// `POST /api/push`. Requires the `push` scope when auth is enabled.
  Future<PushResponse> push(PushRequest request) async {
    final res = await _send(
      () => _http.post(
        _uri('/api/push'),
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode(request.toJson()),
      ),
    );
    return PushResponse.fromJson(_decode(res));
  }

  /// Builds an equivalent `curl` command, handy for demos and debugging.
  String toCurl(PushRequest request, {bool redactToken = true}) {
    final body = const JsonEncoder.withIndent('  ').convert(request.toJson());
    final auth = bearerToken == null
        ? ''
        : " \\\n  -H 'Authorization: Bearer ${redactToken ? r'$GORUSH_TOKEN' : bearerToken}'";
    final escaped = body.replaceAll("'", r"'\''");
    return "curl -X POST '${_uri('/api/push')}'"
        " \\\n  -H 'Content-Type: application/json'$auth"
        " \\\n  -d '$escaped'";
  }

  void close() => _http.close();

  Future<Map<String, dynamic>> _getJson(String path) async {
    final res = await _send(() => _http.get(_uri(path), headers: _headers));
    return _decode(res);
  }

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on GorushException {
      rethrow;
    } catch (e) {
      throw GorushException('Cannot reach ${baseUri.toString()}: $e');
    }
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map<String, dynamic>) json = decoded;
    } on FormatException {
      json = null;
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      final message =
          json?['message'] as String? ??
          (res.body.isEmpty ? res.reasonPhrase ?? 'Request failed' : res.body);
      throw GorushException(message, statusCode: res.statusCode);
    }
    if (json == null) {
      throw GorushException(
        'Unexpected response: ${res.body}',
        statusCode: res.statusCode,
      );
    }
    return json;
  }
}
