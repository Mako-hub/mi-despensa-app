# Flutter wrapper & optional Play Core deferred components
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn com.google.android.play.core.**

# Google ML Kit (evita warnings de clases opcionales no empaquetadas)
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**
-keep class com.google.mlkit.** { *; }

# Firebase / Firestore
-dontwarn com.google.firebase.**
-keepattributes Signature
-keepattributes *Annotation*
