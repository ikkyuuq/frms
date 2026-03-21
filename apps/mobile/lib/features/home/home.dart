/// Home feature exports
///
/// Import this file to access all home-related classes:
/// ```dart
/// import 'package:fms/features/home/home.dart';
/// ```

export 'home_provider.dart';

// Re-export feature dependencies so home screens can import one barrel without
// leaking deep path knowledge into presentation code.
export '../auth/auth.dart';
export '../weather/weather.dart';
