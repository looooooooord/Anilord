# Crashlytics needs the source file and line table to symbolicate an obfuscated
# Dart build into a readable stack trace.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
-keep class com.google.firebase.crashlytics.** { *; }

# Keep the plugin registrants Flutter generates for every platform channel.
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
-keep class io.flutter.plugin.** { *; }

# media_kit / libmpv reaches its native callbacks reflectively.
-keep class com.alexmercerind.** { *; }
-keep class media_kit.** { *; }
-dontwarn com.alexmercerind.**

# hive_ce reads its boxes through generated adapters.
-keep class com.hivedb.** { *; }
-keep class * extends com.hivedb.** { *; }

# Notifications, background work and connectivity.
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class dev.fluttercommunity.workmanager.** { *; }
-keep class be.tramckrijte.workmanager.** { *; }
-keep class dev.fluttercommunity.plus.connectivity.** { *; }
-dontwarn androidx.work.**

# WorkManager starts its workers and the plugin callback by class name.
-keep class androidx.work.** { *; }
-keep class * extends androidx.work.ListenableWorker { <init>(...); }
-keep class * extends androidx.work.InputMerger { <init>(); }

# flutter_local_notifications stores its models as Gson JSON. R8 strips the
# generic signature and the fields, so a release build reads every argument
# back as null and the card is never shown.
-keepattributes Signature,*Annotation*,EnclosingMethod
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.reflect.TypeToken { *; }
-keepclassmembers,allowobfuscation class * {
    @com.google.gson.annotations.SerializedName <fields>;
    @com.google.gson.annotations.Expose <fields>;
}
-dontwarn com.google.gson.**

# Image picking and sharing bridge through intents.
-keep class io.flutter.plugins.imagepicker.** { *; }
-dontwarn io.flutter.plugins.**
