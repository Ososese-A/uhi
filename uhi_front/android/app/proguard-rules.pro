# Release build (R8) rules for Uhi.

# --- AI model (flutter_edge_ai + LiteRT-LM) ---------------------------------
# LiteRT-LM runs through Dart FFI (no Java classes to keep). These cover the
# model downloader's optional TLS providers.
-dontwarn org.bouncycastle.jsse.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**
-keep class com.bbflight.background_downloader.** { *; }

# --- Notifications (flutter_local_notifications) -----------------------------
-keep class com.dexterous.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
