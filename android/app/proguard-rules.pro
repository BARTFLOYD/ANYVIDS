# Flutter / engine
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.**  { *; }
-keep class io.flutter.util.**  { *; }
-keep class io.flutter.view.**  { *; }
-keep class io.flutter.**  { *; }
-keep class io.flutter.plugins.**  { *; }
-keep class io.flutter.embedding.** { *; }

# JNI / FFI — keep all native method declarations
-keepclasseswithmembernames class * {
    native <methods>;
}

# ANYVIDS platform channel host
-keep class app.anyvids.player.MainActivity { *; }

# media_kit / libmpv
-keep class com.alexmercerind.** { *; }
-keep class com.alexmercerind.media_kit_video.** { *; }
-keep class com.alexmercerind.media_kit_libs_android_video.** { *; }
-dontwarn com.alexmercerind.**

# local_auth / biometric
-keep class io.flutter.plugins.localauth.** { *; }
-keep class androidx.biometric.** { *; }
-dontwarn androidx.biometric.**

# permission_handler
-keep class com.baseflow.permissionhandler.** { *; }

# sqflite
-keep class com.tekartik.sqflite.** { *; }

# Keep Parcelable / Serializable
-keepclassmembers class * implements android.os.Parcelable {
    public static final ** CREATOR;
}
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}

# Gson / JSON used by plugins (defensive)
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# Don't strip log for crash triage in first R8 wave
-keepattributes EnclosingMethod,InnerClasses

# Flutter deferred components / Play Core (not used — ignore missing refs)
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**
-dontwarn com.google.android.play.core.**

# Media session service
-keep class app.anyvids.player.MediaPlaybackService { *; }
-keep class android.support.v4.media.** { *; }
-keep class androidx.media.** { *; }
