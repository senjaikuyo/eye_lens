package com.example.eye_lens

import android.content.ActivityNotFoundException
import android.content.Intent
import android.speech.tts.TextToSpeech
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val TTS_SETTINGS_CHANNEL = "com.example.eye_lens/tts_settings"
    }

    private var ttsAudioSynthesizer: TtsAudioSynthesizer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TTS_SETTINGS_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openTtsVoiceDownload" -> {
                    result.success(openTtsVoiceDownloadScreen())
                }
                else -> result.notImplemented()
            }
        }

        ttsAudioSynthesizer?.dispose()
        val synthesizer = TtsAudioSynthesizer(applicationContext)
        ttsAudioSynthesizer = synthesizer

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TtsAudioSynthesizer.METHOD_CHANNEL
        ).setMethodCallHandler(synthesizer)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TtsAudioSynthesizer.PROGRESS_EVENT_CHANNEL
        ).setStreamHandler(synthesizer)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        ttsAudioSynthesizer?.dispose()
        ttsAudioSynthesizer = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        ttsAudioSynthesizer?.dispose()
        ttsAudioSynthesizer = null
        super.onDestroy()
    }

    private fun openTtsVoiceDownloadScreen(): String {
        val installIntent = Intent(TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            startActivity(installIntent)
            return "install_data"
        } catch (_: ActivityNotFoundException) {
            // Lanjut ke pengaturan TTS umum bila OEM tidak mendukung intent unduh langsung.
        } catch (_: Exception) {
            // Lanjut ke fallback berikutnya.
        }

        val settingsIntent = Intent("com.android.settings.TTS_SETTINGS").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            startActivity(settingsIntent)
            return "tts_settings"
        } catch (_: Exception) {
            return "unsupported"
        }
    }
}
