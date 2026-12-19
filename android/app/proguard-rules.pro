# Sefer R8 / ProGuard hardening & obfuscation rules
-repackageclasses ''
-allowaccessmodification
-optimizationpasses 3

# Keep Flutter embedding & engine bridges
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep Sefer native MethodChannel entry points
-keep class com.example.sefer.MainActivity { *; }
-keep class com.example.sefer.SecurityGuard { *; }
-keep class com.example.sefer.ImageCompressionService { *; }

# Keep LiteRT-LM, ML Kit, and NPY libraries
-keep class com.google.ai.edge.litertlm.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class org.jetbrains.bio.npy.** { *; }
-dontwarn com.google.ai.edge.litertlm.**
-dontwarn org.jetbrains.bio.npy.**

# Keep MapLibre GL JNI hooks
-keep class org.maplibre.** { *; }
-dontwarn org.maplibre.**

# Strip verbose/debug/info logs from release APKs to prevent data leaks
-assumenosideeffects class android.util.Log {
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
