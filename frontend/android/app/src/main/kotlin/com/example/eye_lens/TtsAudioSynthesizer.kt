package com.example.eye_lens

import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import android.util.Log
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Synthesizer TTS offline native khusus dokumen berbasis `TextToSpeech.synthesizeToFile`.
 *
 * Menggunakan instance `TextToSpeech` terpisah dari `flutter_tts` agar suara peringatan
 * (`speakAlert`) tidak pernah mengganggu proses sintesis dokumen.
 *
 * Selalu mensintesis pada kecepatan kanonikal `1.0f` dan menggabungkan semua segmen
 * menjadi satu berkas WAV beserta manifest waktu eksak tiap segmen untuk `just_audio`.
 */
class TtsAudioSynthesizer(
    private val context: Context,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        private const val TAG = "TtsAudioSynthesizer"
        const val METHOD_CHANNEL = "com.example.eye_lens/tts_synthesizer"
        const val PROGRESS_EVENT_CHANNEL = "com.example.eye_lens/tts_synthesizer_progress"
        private const val INIT_TIMEOUT_SECONDS = 8L
        private const val SEGMENT_TIMEOUT_SECONDS = 25L
        private const val LANG_ID = "id-ID"
        private const val LANG_EN = "en-US"
    }

    private data class SegmentRequest(
        val index: Int,
        val text: String,
        val charStart: Int,
        val charEnd: Int,
        val languageCode: String,
        val pauseAfterMs: Int,
    )

    private data class SynthesisOutcome(
        val success: Boolean,
        val errorMessage: String? = null,
    )

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "EyeLens-TtsSynth").apply { isDaemon = true }
    }

    @Volatile
    private var progressSink: EventChannel.EventSink? = null

    private val activeSessionId = AtomicInteger(0)
    private val isDisposed = AtomicBoolean(false)

    @Volatile
    private var tts: TextToSpeech? = null
    @Volatile
    private var ttsInitStatus: Int? = null
    private var ttsInitLatch: CountDownLatch? = null
    private val ttsInitLock = Any()

    private val pendingUtterances = ConcurrentHashMap<String, Pair<CountDownLatch, AtomicReferenceOutcome>>()
    private val offlineVoices = ConcurrentHashMap<String, Voice>()
    private val voiceAvailability = ConcurrentHashMap<String, Boolean>()
    @Volatile
    private var voicesScanned = false
    @Volatile
    private var currentEngineLang: String? = null

    private class AtomicReferenceOutcome {
        @Volatile
        var outcome: SynthesisOutcome? = null
    }

    private val utteranceListener = object : UtteranceProgressListener() {
        override fun onStart(utteranceId: String?) {
            // Tidak diperlukan pada sintesis berkas
        }

        override fun onDone(utteranceId: String?) {
            if (utteranceId == null) return
            completeUtterance(utteranceId, SynthesisOutcome(success = true))
        }

        @Deprecated("Deprecated in Java")
        override fun onError(utteranceId: String?) {
            if (utteranceId == null) return
            completeUtterance(utteranceId, SynthesisOutcome(success = false, errorMessage = "tts_error"))
        }

        override fun onError(utteranceId: String?, errorCode: Int) {
            if (utteranceId == null) return
            completeUtterance(
                utteranceId,
                SynthesisOutcome(success = false, errorMessage = "tts_error_$errorCode"),
            )
        }

        override fun onStop(utteranceId: String?, interrupted: Boolean) {
            if (utteranceId == null) return
            completeUtterance(utteranceId, SynthesisOutcome(success = false, errorMessage = "interrupted"))
        }
    }

    private fun completeUtterance(utteranceId: String, outcome: SynthesisOutcome) {
        val entry = pendingUtterances.remove(utteranceId) ?: return
        entry.second.outcome = outcome
        entry.first.countDown()
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        progressSink = events
    }

    override fun onCancel(arguments: Any?) {
        progressSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "synthesizeBatch" -> handleSynthesizeBatch(call, result)
            "cancel" -> {
                val targetSession = call.argument<Int>("sessionId")
                cancelSession(targetSession)
                result.success(true)
            }
            "refreshVoices" -> {
                voicesScanned = false
                offlineVoices.clear()
                voiceAvailability.clear()
                currentEngineLang = null
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun cancelSession(targetSession: Int?) {
        if (targetSession == null || activeSessionId.get() == targetSession) {
            activeSessionId.incrementAndGet()
        }
        // Lepaskan semua latch yang sedang menunggu agar thread pekerja segera berhenti.
        for ((key, entry) in pendingUtterances.entries) {
            if (pendingUtterances.remove(key, entry)) {
                entry.second.outcome = SynthesisOutcome(success = false, errorMessage = "cancelled")
                entry.first.countDown()
            }
        }
        try {
            tts?.stop()
        } catch (_: Exception) {
        }
    }

    private fun handleSynthesizeBatch(call: MethodCall, result: MethodChannel.Result) {
        if (isDisposed.get()) {
            result.error("DISPOSED", "Synthesizer telah dihentikan.", null)
            return
        }

        val sessionId = call.argument<Int>("sessionId") ?: activeSessionId.incrementAndGet()
        val outputPath = call.argument<String>("outputPath")
        val rawSegments = call.argument<List<Map<String, Any?>>>("segments")

        if (outputPath.isNullOrBlank() || rawSegments == null || rawSegments.isEmpty()) {
            result.error("INVALID_ARGS", "Argumen sintesis tidak valid.", null)
            return
        }

        val segments = rawSegments.mapIndexed { idx, map ->
            SegmentRequest(
                index = (map["index"] as? Number)?.toInt() ?: idx,
                text = (map["text"] as? String) ?: "",
                charStart = (map["charStart"] as? Number)?.toInt() ?: 0,
                charEnd = (map["charEnd"] as? Number)?.toInt() ?: 0,
                languageCode = normalizeLangCode((map["languageCode"] as? String) ?: LANG_ID),
                pauseAfterMs = (map["pauseAfterMs"] as? Number)?.toInt() ?: 0,
            )
        }

        // Batalkan sesi sebelumnya agar tidak terjadi penumpukan kerja
        activeSessionId.set(sessionId)
        for ((key, entry) in pendingUtterances.entries) {
            if (pendingUtterances.remove(key, entry)) {
                entry.second.outcome = SynthesisOutcome(success = false, errorMessage = "superseded")
                entry.first.countDown()
            }
        }

        executor.execute {
            runBatchSynthesis(sessionId, File(outputPath), segments, result)
        }
    }

    private fun runBatchSynthesis(
        sessionId: Int,
        outputFile: File,
        segments: List<SegmentRequest>,
        result: MethodChannel.Result,
    ) {
        val tempFiles = ArrayList<File>(segments.size)
        try {
            if (!ensureTtsInitialized()) {
                postError(result, "TTS_INIT_FAILED", "Gagal menginisialisasi mesin TTS Android.")
                return
            }
            if (isSessionCancelled(sessionId)) {
                postResult(result, mapOf("cancelled" to true))
                return
            }

            if (!voicesScanned) {
                scanOfflineVoices()
            }

            val missingVoices = LinkedHashMap<String, String>()
            val stitchInputs = ArrayList<StitchSegmentInput>(segments.size)
            val tempDir = File(context.cacheDir, "tts_synth_tmp").apply { mkdirs() }

            for (i in segments.indices) {
                if (isSessionCancelled(sessionId)) {
                    postResult(result, mapOf("cancelled" to true))
                    return
                }

                val seg = segments[i]
                if (seg.text.trim().isEmpty()) {
                    stitchInputs.add(
                        StitchSegmentInput(
                            segmentIndex = seg.index,
                            charStart = seg.charStart,
                            charEnd = seg.charEnd,
                            languageCode = seg.languageCode,
                            wavFile = null,
                            pauseAfterMs = seg.pauseAfterMs,
                        ),
                    )
                    emitProgress(sessionId, i + 1, segments.size)
                    continue
                }

                val segFile = File(tempDir, "seg_${sessionId}_${seg.index}.wav")
                tempFiles.add(segFile)

                var targetLang = seg.languageCode
                if (voiceAvailability[targetLang] == false) {
                    val fallbackLang = alternateLang(targetLang)
                    missingVoices.putIfAbsent(targetLang, fallbackLang)
                    if (voiceAvailability[fallbackLang] != false) {
                        targetLang = fallbackLang
                    }
                }

                var outcome = synthesizeOneSegment(
                    sessionId = sessionId,
                    segmentIndex = seg.index,
                    text = seg.text,
                    langCode = targetLang,
                    outFile = segFile,
                )

                // Guard 1x fallback ke bahasa alternatif bila voice pack offline tidak tersedia.
                if (!outcome.success && !isSessionCancelled(sessionId)) {
                    val fallbackLang = alternateLang(targetLang)
                    // Timeout bisa sementara; jangan coret suaranya karena itu.
                    val voiceMissing = outcome.errorMessage != "timeout"
                    if (segFile.exists()) segFile.delete()
                    outcome = synthesizeOneSegment(
                        sessionId = sessionId,
                        segmentIndex = seg.index,
                        text = seg.text,
                        langCode = fallbackLang,
                        outFile = segFile,
                    )
                    if (outcome.success) {
                        if (voiceMissing) {
                            voiceAvailability[targetLang] = false
                            missingVoices.putIfAbsent(targetLang, fallbackLang)
                        }
                        targetLang = fallbackLang
                    }
                }

                if (isSessionCancelled(sessionId)) {
                    postResult(result, mapOf("cancelled" to true))
                    return
                }

                if (!outcome.success) {
                    postError(
                        result,
                        "SYNTH_SEGMENT_FAILED",
                        "Gagal mensintesis segmen ${seg.index}: ${outcome.errorMessage ?: "unknown_error"}",
                    )
                    return
                }

                // Segmen berupa tanda baca murni (mis. "---" atau "•") dapat
                // menghasilkan WAV 44 byte tanpa frame audio; lanjutkan aman.
                val usableWav = if (segFile.exists() && segFile.length() > 44L) segFile else null

                stitchInputs.add(
                    StitchSegmentInput(
                        segmentIndex = seg.index,
                        charStart = seg.charStart,
                        charEnd = seg.charEnd,
                        languageCode = targetLang,
                        wavFile = usableWav,
                        pauseAfterMs = seg.pauseAfterMs,
                    ),
                )
                emitProgress(sessionId, i + 1, segments.size)
            }

            if (isSessionCancelled(sessionId)) {
                postResult(result, mapOf("cancelled" to true))
                return
            }

            val stitched = WavStitcher.stitch(stitchInputs, outputFile)
            if (stitched.totalDurationMs <= 0) {
                postError(
                    result,
                    "SYNTH_EMPTY_AUDIO",
                    "Hasil sintesis audio kosong.",
                )
                return
            }
            val payload = hashMapOf<String, Any>(
                "cancelled" to false,
                "filePath" to stitched.filePath,
                "totalDurationMs" to stitched.totalDurationMs,
                "sampleRate" to stitched.sampleRate,
                "missingVoices" to missingVoices,
                "segments" to stitched.segments.map { seg ->
                    hashMapOf<String, Any>(
                        "index" to seg.segmentIndex,
                        "charStart" to seg.charStart,
                        "charEnd" to seg.charEnd,
                        "languageCode" to seg.languageCode,
                        "startMs" to seg.startMs,
                        "endMs" to seg.endMs,
                        "speechStartMs" to seg.speechStartMs,
                        "speechEndMs" to seg.speechEndMs,
                    )
                },
            )
            postResult(result, payload)
        } catch (e: Exception) {
            Log.e(TAG, "Batch synthesis error", e)
            postError(result, "SYNTH_EXCEPTION", e.message ?: "Synthesis error")
        } finally {
            for (f in tempFiles) {
                try {
                    if (f.exists()) f.delete()
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun synthesizeOneSegment(
        sessionId: Int,
        segmentIndex: Int,
        text: String,
        langCode: String,
        outFile: File,
    ): SynthesisOutcome {
        val engine = tts ?: return SynthesisOutcome(false, "tts_null")
        applyEngineLanguage(engine, langCode)

        val utteranceId = "EYELENS_SYNTH_${sessionId}_${segmentIndex}_${System.nanoTime()}"
        val latch = CountDownLatch(1)
        val holder = AtomicReferenceOutcome()
        pendingUtterances[utteranceId] = latch to holder

        val params = Bundle().apply {
            putString(TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID, utteranceId)
        }

        val status = try {
            engine.synthesizeToFile(text, params, outFile, utteranceId)
        } catch (e: Exception) {
            pendingUtterances.remove(utteranceId)
            return SynthesisOutcome(false, e.message ?: "synthesize_exception")
        }

        if (status != TextToSpeech.SUCCESS) {
            pendingUtterances.remove(utteranceId)
            return SynthesisOutcome(false, "synthesize_enqueue_failed_$status")
        }

        val completed = try {
            latch.await(SEGMENT_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        } catch (_: InterruptedException) {
            pendingUtterances.remove(utteranceId)
            return SynthesisOutcome(false, "interrupted")
        }

        if (!completed) {
            pendingUtterances.remove(utteranceId)
            try {
                engine.stop()
            } catch (_: Exception) {
            }
            return SynthesisOutcome(false, "timeout")
        }

        return holder.outcome ?: SynthesisOutcome(false, "no_outcome")
    }

    private fun applyEngineLanguage(engine: TextToSpeech, langCode: String) {
        if (currentEngineLang == langCode) return
        val offlineVoice = offlineVoices[langCode]
        if (offlineVoice != null) {
            try {
                engine.voice = offlineVoice
            } catch (_: Exception) {
            }
        }
        try {
            engine.language = Locale.forLanguageTag(langCode)
        } catch (_: Exception) {
        }
        // Selalu gunakan kecepatan kanonikal 1.0x; ExoPlayer menangani 1.25x / 1.5x / 2.0x real-time.
        engine.setSpeechRate(1.0f)
        engine.setPitch(1.0f)
        currentEngineLang = langCode
    }

    private fun ensureTtsInitialized(): Boolean {
        if (tts != null && ttsInitStatus == TextToSpeech.SUCCESS) return true
        val latch: CountDownLatch
        synchronized(ttsInitLock) {
            if (tts != null && ttsInitStatus == TextToSpeech.SUCCESS) return true
            val existingLatch = ttsInitLatch
            if (existingLatch != null && tts != null && ttsInitStatus == null) {
                latch = existingLatch
            } else {
                latch = CountDownLatch(1)
                ttsInitLatch = latch
                ttsInitStatus = null
                currentEngineLang = null
                voicesScanned = false
                val initRunnable = Runnable {
                    try {
                        tts = TextToSpeech(context.applicationContext) { status ->
                            ttsInitStatus = status
                            if (status == TextToSpeech.SUCCESS) {
                                tts?.setOnUtteranceProgressListener(utteranceListener)
                                tts?.setSpeechRate(1.0f)
                                tts?.setPitch(1.0f)
                            }
                            latch.countDown()
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Failed creating TextToSpeech instance", e)
                        ttsInitStatus = TextToSpeech.ERROR
                        latch.countDown()
                    }
                }
                if (Looper.myLooper() == Looper.getMainLooper()) {
                    initRunnable.run()
                } else {
                    mainHandler.post(initRunnable)
                }
            }
        }

        val ok = try {
            latch.await(INIT_TIMEOUT_SECONDS, TimeUnit.SECONDS)
        } catch (_: InterruptedException) {
            false
        }
        return ok && ttsInitStatus == TextToSpeech.SUCCESS && tts != null
    }

    private fun scanOfflineVoices() {
        val engine = tts ?: return
        offlineVoices.clear()
        val foundOffline = HashMap<String, Boolean>()
        var parsedVoices = false

        try {
            val voices = engine.voices
            if (voices != null && voices.isNotEmpty()) {
                for (voice in voices) {
                    val tag = voice.locale?.toLanguageTag()?.lowercase(Locale.ROOT) ?: continue
                    val targetCode = when {
                        tag == "id-id" || tag.startsWith("id-") -> LANG_ID
                        tag == "en-us" || tag.startsWith("en-") -> LANG_EN
                        else -> null
                    } ?: continue

                    parsedVoices = true
                    val notInstalled = voice.features?.contains(
                        TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED,
                    ) == true
                    val isOfflineReady = !voice.isNetworkConnectionRequired && !notInstalled

                    if (isOfflineReady) {
                        foundOffline[targetCode] = true
                        val isExact = tag == targetCode.lowercase(Locale.ROOT)
                        if (!offlineVoices.containsKey(targetCode) || isExact) {
                            offlineVoices[targetCode] = voice
                        }
                    } else {
                        foundOffline.putIfAbsent(targetCode, false)
                    }
                }
            }
        } catch (_: Exception) {
        }

        for (code in listOf(LANG_ID, LANG_EN)) {
            if (parsedVoices && foundOffline.containsKey(code)) {
                voiceAvailability[code] = foundOffline[code] == true
            } else {
                val available = try {
                    engine.isLanguageAvailable(Locale.forLanguageTag(code)) >= TextToSpeech.LANG_AVAILABLE
                } catch (_: Exception) {
                    true
                }
                voiceAvailability[code] = available
            }
        }
        voicesScanned = true
    }

    private fun isSessionCancelled(sessionId: Int): Boolean {
        return isDisposed.get() || activeSessionId.get() != sessionId
    }

    private fun emitProgress(sessionId: Int, completed: Int, total: Int) {
        val sink = progressSink ?: return
        mainHandler.post {
            try {
                sink.success(
                    hashMapOf(
                        "sessionId" to sessionId,
                        "completed" to completed,
                        "total" to total,
                    ),
                )
            } catch (_: Exception) {
            }
        }
    }

    private fun postResult(result: MethodChannel.Result, value: Any?) {
        mainHandler.post {
            try {
                result.success(value)
            } catch (_: Exception) {
            }
        }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String) {
        mainHandler.post {
            try {
                result.error(code, message, null)
            } catch (_: Exception) {
            }
        }
    }

    private fun normalizeLangCode(code: String): String {
        return if (code.lowercase(Locale.ROOT).startsWith("en")) LANG_EN else LANG_ID
    }

    private fun alternateLang(code: String): String {
        return if (code == LANG_EN) LANG_ID else LANG_EN
    }

    fun dispose() {
        if (!isDisposed.compareAndSet(false, true)) return
        cancelSession(null)
        progressSink = null
        executor.shutdownNow()
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (_: Exception) {
        }
        tts = null
    }
}
