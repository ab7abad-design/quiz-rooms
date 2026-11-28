# The ad library (Google Mobile Ads) starts WorkManager when the app opens.
# WorkManager builds its database (Room) by reflection, so the shrinker must
# keep the generated database classes and their constructors, or the release
# app closes at start ("Failed to create an instance of
# androidx.work.impl.WorkDatabase").
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.impl.** { *; }
-dontwarn androidx.work.**
