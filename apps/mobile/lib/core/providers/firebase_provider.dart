import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fms/core/config/config.dart';

/// Firebase Database instance - prefers URL from firebase_options.dart,
/// with .env fallback when explicitly provided.
final firebaseDatabaseProvider = Provider<FirebaseDatabase>((ref) {
  return FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL: AppEnvironment.firebaseDatabaseUrl,
  );
});
