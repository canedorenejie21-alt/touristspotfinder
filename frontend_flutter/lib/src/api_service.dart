import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ApiService {
  ApiService({http.Client? client}) : _client = client ?? http.Client();

  static const _tokenKey = 'tourism_access_token';
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://192.168.101.14:8000',
  );

  final http.Client _client;
  String? _token;

  String? get token => _token;

  Future<void> loadStoredToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
  }

  Future<void> persistToken(String? token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    if (token == null || token.isEmpty) {
      await prefs.remove(_tokenKey);
      return;
    }
    await prefs.setString(_tokenKey, token);
  }

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final normalizedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$normalizedBase$path').replace(
      queryParameters: query?.map(
        (key, value) => MapEntry(key, value?.toString()),
      ),
    );
  }

  Map<String, String> _headers({bool json = true}) {
    final headers = <String, String>{};
    if (json) {
      headers['Content-Type'] = 'application/json';
    }
    if (_token != null && _token!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    final response = await _client.send(
      http.Request(method, _uri(path, query))
        ..headers.addAll(_headers())
        ..body = body == null ? '' : jsonEncode(body),
    );
    final payload = await response.stream.bytesToString();
    final decoded = payload.isEmpty ? null : jsonDecode(payload);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        (decoded is Map<String, dynamic> ? decoded['error'] : null)
                ?.toString() ??
            'Request failed.',
      );
    }
    return decoded;
  }

  Future<SessionStateModel> getSession() async {
    final json = await _request('GET', '/api/session') as Map<String, dynamic>;
    return SessionStateModel.fromJson(json);
  }

  Future<AuthResponse> login({
    required String provider,
    required String displayName,
    required String email,
  }) async {
    final json =
        await _request(
              'POST',
              '/api/auth/login',
              body: {
                'provider': provider,
                'displayName': displayName,
                'email': email,
              },
            )
            as Map<String, dynamic>;
    final response = AuthResponse.fromJson(json);
    await persistToken(response.accessToken);
    return response;
  }

  Future<AuthResponse> register({
    required String displayName,
    required String email,
    required String password,
  }) async {
    final json =
        await _request(
          'POST',
          '/api/auth/register',
          body: {
            'displayName': displayName,
            'email': email,
            'password': password,
          },
        )
        as Map<String, dynamic>;
    final response = AuthResponse.fromJson(json);
    await persistToken(response.accessToken);
    return response;
  }

  Future<AuthResponse> loginManual({
    required String email,
    required String password,
  }) async {
    final json =
        await _request(
          'POST',
          '/api/auth/login-manual',
          body: {
            'email': email,
            'password': password,
          },
        )
        as Map<String, dynamic>;
    final response = AuthResponse.fromJson(json);
    await persistToken(response.accessToken);
    return response;
  }

  Future<void> logout() async {
    await _request('POST', '/api/auth/logout');
    await persistToken(null);
  }

  Future<List<LocationItem>> getLocations({String? region}) async {
    final json =
        await _request(
              'GET',
              '/api/locations',
              query: region == null ? null : {'region': region},
            )
            as List<dynamic>;
    return json
        .map(
          (item) =>
              LocationItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<List<VisitItem>> getVisits() async {
    final json = await _request('GET', '/api/visits') as List<dynamic>;
    return json
        .map(
          (item) => VisitItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<List<FeedbackItem>> getFeedback() async {
    final json = await _request('GET', '/api/feedback') as List<dynamic>;
    return json
        .map(
          (item) =>
              FeedbackItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<List<CommentItem>> getComments() async {
    final json = await _request('GET', '/api/comments') as List<dynamic>;
    return json
        .map(
          (item) =>
              CommentItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<List<PhotoItem>> getPhotos() async {
    final json = await _request('GET', '/api/photos') as List<dynamic>;
    return json
        .map(
          (item) => PhotoItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<List<LocationItem>> getRecommendations() async {
    final json = await _request('GET', '/api/recommendations') as List<dynamic>;
    return json
        .map(
          (item) =>
              LocationItem.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<AnalyticsItem> getAnalytics() async {
    final json =
        await _request('GET', '/api/analytics') as Map<String, dynamic>;
    return AnalyticsItem.fromJson(json);
  }

  Future<LocationItem> getNearest(double latitude, double longitude) async {
    final json =
        await _request(
              'GET',
              '/api/nearest',
              query: {'lat': latitude, 'lng': longitude},
            )
            as Map<String, dynamic>;
    return LocationItem.fromJson(json);
  }

  Future<void> createVisit({
    required String note,
    required double latitude,
    required double longitude,
    required int? locationId,
    required String customPlaceName,
  }) async {
    await _request(
      'POST',
      '/api/visits',
      body: {
        'note': note,
        'latitude': latitude,
        'longitude': longitude,
        'locationId': locationId,
        'customPlaceName': customPlaceName,
      },
    );
  }

  Future<void> createFeedback({
    required int? locationId,
    required int rating,
    required String message,
  }) async {
    await _request(
      'POST',
      '/api/feedback',
      body: {'locationId': locationId, 'rating': rating, 'message': message},
    );
  }

  Future<void> createComment({required String comment}) async {
    await _request('POST', '/api/comments', body: {'comment': comment});
  }

  Future<void> createPhoto({
    required int locationId,
    required String caption,
    required String imageData,
    required String fileName,
  }) async {
    await _request(
      'POST',
      '/api/photos',
      body: {
        'locationId': locationId,
        'caption': caption,
        'imageData': imageData,
        'fileName': fileName,
      },
    );
  }
}
