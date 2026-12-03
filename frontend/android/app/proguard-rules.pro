# Flutter rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Google ML Kit rules
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-keep class com.google.mlkit.** { *; }
-keep interface com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }

# Camera & AndroidX
-keep class androidx.camera.** { *; }
-keep class androidx.concurrent.futures.** { *; }

# ONNX Runtime (mobile_ocr / PP-OCRv5)
# JNI memanggil kelas Java berdasarkan nama, jadi obfuscation R8 membuat
# ai.onnxruntime.TensorInfo tidak ditemukan dan proses abort saat inferensi.
-keep class ai.onnxruntime.** { *; }
-keep interface ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**

# Flutter deferred components (Play Core opsional, tidak dipakai app ini)
-dontwarn com.google.android.play.core.**
-dontwarn io.flutter.embedding.engine.deferredcomponents.**
