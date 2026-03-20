# Flutter-specific ProGuard rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Firebase
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }

# Google Play Core (required by Flutter deferred components)
-keep class com.google.android.play.core.** { *; }
-dontwarn com.google.android.play.core.**

# Mapbox
-keep class com.mapbox.** { *; }
-dontwarn com.mapbox.**

# Dio
-keep class okhttp3.** { *; }
-keep class retrofit2.** { *; }

# Gson (used by some plugins)
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.** { *; }

# Riverpod
-keep class com.riverpod.** { *; }

# Facebook Login
-keep class com.facebook.** { *; }

# Geolocator
-keep class com.baseflow.geolocator.** { *; }

# Google Sign In
-keep class com.google.android.gms.auth.** { *; }

# Prevent stripping of native methods
-keepclasseswithmembernames class * {
    native <methods>;
}
