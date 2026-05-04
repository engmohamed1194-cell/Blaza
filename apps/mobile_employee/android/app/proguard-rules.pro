# R8 (release minify) — keep Firebase / Play services types used via reflection.
# See https://firebase.google.com/docs/android/troubleshooting#proguard

-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod
-keepattributes InnerClasses
-keepattributes Exceptions

-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
