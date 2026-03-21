/// Base exception class for all API-related errors.
///
/// This provides a consistent way to handle errors across the app.
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final dynamic originalError;

  const ApiException({
    required this.message,
    this.statusCode,
    this.originalError,
  });

  /// Factory constructor for timeout errors
  factory ApiException.timeout() => const TimeoutException();

  /// Factory constructor for no connection errors
  factory ApiException.noConnection() => const NoInternetException();

  /// Factory constructor based on HTTP status code
  factory ApiException.fromStatusCode(int statusCode, String? message) {
    switch (statusCode) {
      case 401:
        return ApiException(
          message: message ?? 'Unauthorized. Please login again.',
          statusCode: statusCode,
        );
      case 403:
        return ApiException(
          message: message ?? 'Access denied.',
          statusCode: statusCode,
        );
      case 404:
        return ApiException(
          message: message ?? 'Resource not found.',
          statusCode: statusCode,
        );
      case 422:
        return ApiException(
          // Keep generic wording here; field-level details should come from
          // backend `message` when available.
          message: message ?? 'Validation error.',
          statusCode: statusCode,
        );
      case >= 500:
        return ServerException(message: message, statusCode: statusCode);
      default:
        return ApiException(
          message: message ?? 'An error occurred.',
          statusCode: statusCode,
        );
    }
  }

  @override
  String toString() => 'ApiException: $message (status: $statusCode)';

  /// Check if this is a network connectivity error
  bool get isNetworkError => statusCode == null;

  /// Check if this is a client error (4xx)
  bool get isClientError =>
      statusCode != null && statusCode! >= 400 && statusCode! < 500;

  /// Check if this is a server error (5xx)
  bool get isServerError => statusCode != null && statusCode! >= 500;

  /// Check if this is an authentication error
  bool get isAuthError => statusCode == 401 || statusCode == 403;

  /// Check if resource was not found
  bool get isNotFound => statusCode == 404;
}

/// Exception for when there's no internet connection
class NoInternetException extends ApiException {
  const NoInternetException()
    : super(message: 'No internet connection. Please check your network.');
}

/// Exception for request timeout
class TimeoutException extends ApiException {
  const TimeoutException()
    : super(message: 'Request timed out. Please try again.');
}

/// Exception for server errors
class ServerException extends ApiException {
  const ServerException({String? message, int? statusCode})
    : super(
        message: message ?? 'Server error occurred. Please try again later.',
        statusCode: statusCode,
      );
}

/// Exception for when data parsing fails
class ParseException extends ApiException {
  const ParseException({String? message})
    : super(message: message ?? 'Failed to parse response data.');
}
