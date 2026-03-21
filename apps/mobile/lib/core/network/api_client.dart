import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/config/config.dart';

import 'api_exception.dart';

/// Core API client using Dio
/// This is the foundation for all network requests in the app
class ApiClient {
  ApiClient({String? baseUrl, Dio? dio, FirebaseAuth? firebaseAuth})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl ?? AppEnvironment.apiBaseUrl,
              connectTimeout: Duration(
                seconds: AppEnvironment.apiTimeoutSeconds,
              ),
              receiveTimeout: Duration(
                seconds: AppEnvironment.apiTimeoutSeconds,
              ),
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
            ),
          ),
      _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance {
    // Add token refresh interceptor
    _dio.interceptors.add(_createTokenRefreshInterceptor());

    // Add logging interceptor in debug mode
    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(requestBody: true, responseBody: true, error: true),
      );
    }
  }

  final Dio _dio;
  final FirebaseAuth _firebaseAuth;
  bool _isRefreshing = false;
  // Potential issue: this queue is currently unused; concurrent requests that
  // fail with 401 while refresh is in-flight are not retried automatically.
  final List<Future<void> Function()> _pendingRetryQueue = [];

  /// Create interceptor that handles token refresh on 401 errors
  Interceptor _createTokenRefreshInterceptor() {
    return InterceptorsWrapper(
      onRequest: (options, handler) async {
        // Before each request, ensure we have a fresh token
        // This proactively refreshes if the token is about to expire
        // Errors are swallowed in _ensureFreshToken so transient auth checks do
        // not block unrelated requests.
        await _ensureFreshToken();
        handler.next(options);
      },
      onError: (error, handler) async {
        // Handle 401 Unauthorized errors
        if (error.response?.statusCode == 401 && !_isRefreshing) {
          _isRefreshing = true;
          try {
            debugPrint('ApiClient: Got 401, attempting token refresh');

            final refreshed = await _refreshToken();

            if (refreshed) {
              debugPrint(
                'ApiClient: Token refreshed successfully, retrying request',
              );

              // Retry the original request with new token
              final req = error.requestOptions;
              final token = _dio.options.headers['Authorization'];
              // Re-attach the refreshed Authorization header because Dio keeps
              // the original request headers when replaying requests.
              req.headers['Authorization'] = token;

              final response = await _dio.fetch<dynamic>(req);
              return handler.resolve(response);
            }
          } catch (e) {
            debugPrint('ApiClient: Token refresh failed: $e');
          } finally {
            _isRefreshing = false;
          }
        }
        handler.next(error);
      },
    );
  }

  /// Ensure the token is fresh before making a request
  Future<void> _ensureFreshToken() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return;

    try {
      // Get the current token metadata
      final tokenResult = await user.getIdTokenResult();
      final expirationTime = tokenResult.expirationTime;

      if (expirationTime != null) {
        // Refresh if token expires within the next 5 minutes
        final now = DateTime.now();
        const buffer = Duration(minutes: 5);

        if (expirationTime.isBefore(now.add(buffer))) {
          debugPrint('ApiClient: Token expiring soon, proactively refreshing');
          await _refreshToken();
        }
      }
    } catch (e) {
      debugPrint('ApiClient: Error checking token freshness: $e');
    }
  }

  /// Refresh the Firebase ID token and update the authorization header
  Future<bool> _refreshToken() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      debugPrint('ApiClient: No user to refresh token for');
      return false;
    }

    try {
      // Force refresh the token
      final idToken = await user.getIdToken(true);
      if (idToken != null) {
        // Refresh backend session cookie/token pair as well so Firebase and API
        // auth state remain aligned after long-lived app sessions.
        // Uses the same Dio instance so base URL/environment routing stays
        // consistent with all other API calls.
        await _dio.post('/api/v1/auth/firebase', data: {'id_token': idToken});
        setAuthToken(idToken);
        debugPrint('ApiClient: Token refreshed and set');
        return true;
      }
    } catch (e) {
      debugPrint('ApiClient: Failed to refresh token: $e');
    }
    return false;
  }

  /// Add authorization header (call this after login)
  void setAuthToken(String token) {
    _dio.options.headers['Authorization'] = 'Bearer $token';
  }

  /// Remove authorization header (call this after logout)
  void clearAuthToken() {
    _dio.options.headers.remove('Authorization');
  }

  /// GET request
  Future<T> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(dynamic data)? parser,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
      );
      return _handleResponse(response, parser);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// POST request
  Future<T> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(dynamic data)? parser,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      );
      return _handleResponse(response, parser);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// PUT request
  Future<T> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(dynamic data)? parser,
  }) async {
    try {
      final response = await _dio.put<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      );
      return _handleResponse(response, parser);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// DELETE request
  Future<T> delete<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    T Function(dynamic data)? parser,
  }) async {
    try {
      final response = await _dio.delete<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      );
      return _handleResponse(response, parser);
    } on DioException catch (e) {
      throw _handleDioError(e);
    }
  }

  /// Handle successful response
  T _handleResponse<T>(
    Response<dynamic> response,
    T Function(dynamic data)? parser,
  ) {
    if (parser != null) {
      return parser(response.data);
    }
    // Allow callers to opt into raw response objects without forcing parser
    // boilerplate for simple primitive/list payloads.
    if (response.data is T) {
      // Runtime type check keeps generic call sites concise while still failing
      // fast when the expected shape drifts.
      return response.data as T;
    }
    throw ApiException(
      message:
          'Unexpected response type: expected $T, got ${response.data.runtimeType}',
    );
  }

  /// Convert DioException to ApiException
  ApiException _handleDioError(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException.timeout();
      case DioExceptionType.connectionError:
        return ApiException.noConnection();
      case DioExceptionType.badResponse:
        final statusCode = error.response?.statusCode ?? 0;
        final message = _extractErrorMessage(error.response?.data);
        return ApiException.fromStatusCode(statusCode, message);
      case DioExceptionType.cancel:
        return const ApiException(message: 'Request cancelled');
      default:
        return ApiException(message: error.message ?? 'Unknown error occurred');
    }
  }

  /// Extract error message from response data
  String? _extractErrorMessage(dynamic data) {
    if (data is Map<String, dynamic>) {
      return data['message'] as String? ??
          data['error'] as String? ??
          data['detail'] as String?;
    }
    return null;
  }
}

/// Provider for the API client
/// Use this in your repositories to make network requests
/// Uses the environment-specific base URL by default
final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient();
});

/// Provider for API client with custom base URL
/// Example: ref.watch(apiClientWithBaseUrlProvider('https://api.example.com'))
final apiClientWithBaseUrlProvider = Provider.family<ApiClient, String>((
  ref,
  baseUrl,
) {
  return ApiClient(baseUrl: baseUrl);
});
