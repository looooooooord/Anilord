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
-keep class dev.fluttercommunity.plus.connectivity.** { *; }
-dontwarn androidx.work.**

# Image picking and sharing bridge through intents.
-keep class io.flutter.plugins.imagepicker.** { *; }
-dontwarn io.flutter.plugins.**
