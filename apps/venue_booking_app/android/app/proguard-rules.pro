# Preserve Credential Manager & Google Identity Services classes during R8 minification.
-keep class androidx.credentials.** { *; }
-dontwarn androidx.credentials.**
-keep class com.google.android.libraries.identity.googleid.** { *; }
-dontwarn com.google.android.libraries.identity.googleid.**
-keep class com.google.android.gms.auth.** { *; }
-keep class io.flutter.plugins.googlesignin.** { *; }
