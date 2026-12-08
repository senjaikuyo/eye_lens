package com.example.eye_lens

import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Data hasil penguraian berkas WAV PCM (mono 16-bit setelah normalisasi channel).
 */
data class ParsedWavAudio(
    val sampleRate: Int,
    val samples: ShortArray,
)

/**
 * Input satu segmen audio yang akan digabung ke dalam satu berkas WAV dokumen.
 */
data class StitchSegmentInput(
    val segmentIndex: Int,
    val charStart: Int,
    val charEnd: Int,
    val languageCode: String,
    val wavFile: File?,
    val pauseAfterMs: Int,
)

/**
 * Metadata waktu eksak satu segmen di dalam berkas WAV gabungan.
 */
data class StitchedSegmentTiming(
    val segmentIndex: Int,
    val charStart: Int,
    val charEnd: Int,
    val languageCode: String,
    val startMs: Int,
    val endMs: Int,
    val speechStartMs: Int,
    val speechEndMs: Int,
)

/**
 * Hasil akhir penggabungan beberapa WAV segmen menjadi satu berkas WAV utuh.
 */
data class StitchedWavResult(
    val filePath: String,
    val totalDurationMs: Int,
    val sampleRate: Int,
    val segments: List<StitchedSegmentTiming>,
)

/**
 * Utilitas ringan untuk membaca WAV hasil Android `TextToSpeech.synthesizeToFile`,
 * menormalisasi sample rate & channel (penting saat teks campur id-ID + en-US),
 * mendeteksi batas suara nyata (trim silence via RMS 10ms), menyisipkan jeda
 * antar paragraf eksak, dan menggabungkannya ke satu berkas WAV streaming-friendly.
 */
object WavStitcher {
    private const val DEFAULT_SAMPLE_RATE = 24000
    private const val WAV_HEADER_SIZE = 44

    fun parseWav(file: File): ParsedWavAudio? {
        if (!file.exists() || file.length() < WAV_HEADER_SIZE) return null
        val bytes = file.readBytes()
        if (bytes.size < WAV_HEADER_SIZE) return null

        // Verifikasi header RIFF / WAVE
        if (readAscii(bytes, 0, 4) != "RIFF" || readAscii(bytes, 8, 4) != "WAVE") {
            return null
        }

        var audioFormat = 1
        var numChannels = 1
        var sampleRate = 0
        var bitsPerSample = 16
        var dataOffset = -1
        var dataSize = 0

        var offset = 12
        while (offset + 8 <= bytes.size) {
            val chunkId = readAscii(bytes, offset, 4)
            val chunkSize = readIntLE(bytes, offset + 4)
            val chunkDataStart = offset + 8
            if (chunkSize < 0 || chunkDataStart > bytes.size) break

            val safeChunkSize = min(chunkSize, bytes.size - chunkDataStart)
            when (chunkId) {
                "fmt " -> {
                    if (safeChunkSize >= 16) {
                        audioFormat = readShortLE(bytes, chunkDataStart).toInt() and 0xFFFF
                        numChannels = readShortLE(bytes, chunkDataStart + 2).toInt() and 0xFFFF
                        sampleRate = readIntLE(bytes, chunkDataStart + 4)
                        bitsPerSample = readShortLE(bytes, chunkDataStart + 14).toInt() and 0xFFFF
                    }
                }
                "data" -> {
                    dataOffset = chunkDataStart
                    dataSize = safeChunkSize
                }
            }

            // Chunk WAV ganjil diikuti 1 byte padding (word alignment)
            val paddedSize = chunkSize + (chunkSize and 1)
            val nextOffset = chunkDataStart + paddedSize
            if (nextOffset <= offset) break
            offset = nextOffset
        }

        if (sampleRate <= 0 || numChannels <= 0 || dataOffset < 0 || dataSize <= 0) {
            return null
        }

        val samples = decodeToMonoPcm16(
            bytes = bytes,
            offset = dataOffset,
            length = dataSize,
            audioFormat = audioFormat,
            numChannels = numChannels,
            bitsPerSample = bitsPerSample,
        )
        return ParsedWavAudio(sampleRate = sampleRate, samples = samples)
    }

    /**
     * Menggabungkan segmen-segmen WAV secara berurutan langsung ke [outputFile]
     * tanpa menampung seluruh PCM di memori heap.
     */
    fun stitch(
        inputs: List<StitchSegmentInput>,
        outputFile: File,
    ): StitchedWavResult {
        outputFile.parentFile?.mkdirs()
        val tempOutput = File(outputFile.parentFile, "${outputFile.name}.tmp")

        var targetSampleRate = 0
        val timings = ArrayList<StitchedSegmentTiming>(inputs.size)
        var totalFrames = 0L

        BufferedOutputStream(FileOutputStream(tempOutput), 64 * 1024).use { out ->
            // Tulis placeholder header 44 byte; akan diisi akurat setelah semua PCM selesai.
            out.write(ByteArray(WAV_HEADER_SIZE))

            for (i in inputs.indices) {
                val input = inputs[i]
                val parsed = input.wavFile?.let { parseWav(it) }

                val normalizedSamples: ShortArray = if (parsed != null && parsed.samples.isNotEmpty()) {
                    if (targetSampleRate == 0) {
                        targetSampleRate = parsed.sampleRate
                    }
                    resampleMono(parsed.samples, parsed.sampleRate, targetSampleRate)
                } else {
                    ShortArray(0)
                }

                val effectiveRate = if (targetSampleRate > 0) targetSampleRate else DEFAULT_SAMPLE_RATE
                val startMs = framesToMs(totalFrames, effectiveRate)

                val segmentFrames = normalizedSamples.size
                if (segmentFrames > 0) {
                    writePcm16LE(out, normalizedSamples)
                    totalFrames += segmentFrames
                }

                val endMs = framesToMs(totalFrames, effectiveRate)
                val (relStartMs, relEndMs) = detectSpeechBoundsMs(normalizedSamples, effectiveRate)
                val speechStartMs = (startMs + relStartMs).coerceIn(startMs, endMs)
                val speechEndMs = (startMs + relEndMs).coerceIn(speechStartMs, endMs)

                timings.add(
                    StitchedSegmentTiming(
                        segmentIndex = input.segmentIndex,
                        charStart = input.charStart,
                        charEnd = input.charEnd,
                        languageCode = input.languageCode,
                        startMs = startMs,
                        endMs = endMs,
                        speechStartMs = speechStartMs,
                        speechEndMs = speechEndMs,
                    ),
                )

                // Sisipkan jeda hening eksak antar paragraf (kecuali sesudah segmen terakhir)
                val isLast = i == inputs.lastIndex
                if (!isLast && input.pauseAfterMs > 0) {
                    if (targetSampleRate == 0) {
                        targetSampleRate = DEFAULT_SAMPLE_RATE
                    }
                    val silenceFrames = ((targetSampleRate.toLong() * input.pauseAfterMs) / 1000L).toInt()
                    if (silenceFrames > 0) {
                        writeSilencePcm16(out, silenceFrames)
                        totalFrames += silenceFrames
                    }
                }
            }
            out.flush()
        }

        val finalSampleRate = if (targetSampleRate > 0) targetSampleRate else DEFAULT_SAMPLE_RATE
        val dataBytes = totalFrames * 2L
        writeWavHeader(tempOutput, finalSampleRate, dataBytes)

        if (outputFile.exists()) {
            outputFile.delete()
        }
        if (!tempOutput.renameTo(outputFile)) {
            tempOutput.copyTo(outputFile, overwrite = true)
            tempOutput.delete()
        }

        val totalDurationMs = framesToMs(totalFrames, finalSampleRate)
        return StitchedWavResult(
            filePath = outputFile.absolutePath,
            totalDurationMs = totalDurationMs,
            sampleRate = finalSampleRate,
            segments = timings,
        )
    }

    /**
     * Mendeteksi awal dan akhir suara bicara nyata di dalam PCM segmen
     * menggunakan energi RMS per jendela 10 ms untuk memangkas hening awal/akhir
     * bawaan Google TTS.
     */
    fun detectSpeechBoundsMs(samples: ShortArray, sampleRate: Int): Pair<Int, Int> {
        if (samples.isEmpty() || sampleRate <= 0) return 0 to 0
        val durationMs = framesToMs(samples.size.toLong(), sampleRate)
        val windowSize = max(1, sampleRate / 100) // 10 ms per jendela
        val windowCount = (samples.size + windowSize - 1) / windowSize
        if (windowCount <= 1) return 0 to durationMs

        val rmsValues = DoubleArray(windowCount)
        var peakRms = 0.0
        for (w in 0 until windowCount) {
            val start = w * windowSize
            val end = min(samples.size, start + windowSize)
            var sumSq = 0.0
            for (idx in start until end) {
                val s = samples[idx].toDouble()
                sumSq += s * s
            }
            val rms = sqrt(sumSq / max(1, end - start))
            rmsValues[w] = rms
            if (rms > peakRms) peakRms = rms
        }

        if (peakRms < 120.0) {
            return 0 to durationMs
        }

        // Ambang adaptif di atas noise floor (~-43 dBFS) dan 4% dari puncak energi
        val threshold = max(220.0, peakRms * 0.04)
        var firstActive = -1
        var lastActive = -1
        for (w in 0 until windowCount) {
            if (rmsValues[w] >= threshold) {
                if (firstActive == -1) firstActive = w
                lastActive = w
            }
        }

        if (firstActive == -1 || lastActive < firstActive) {
            return 0 to durationMs
        }

        val marginMs = 20
        val startMs = max(0, firstActive * 10 - marginMs)
        val endMs = min(durationMs, (lastActive + 1) * 10 + marginMs)
        if (endMs <= startMs) return 0 to durationMs
        return startMs to endMs
    }

    /**
     * Resampling linear ringan untuk menyamakan sample rate segmen bahasa yang berbeda.
     */
    fun resampleMono(samples: ShortArray, fromRate: Int, toRate: Int): ShortArray {
        if (samples.isEmpty() || fromRate == toRate || fromRate <= 0 || toRate <= 0) {
            return samples
        }
        val outLength = max(1, ((samples.size.toLong() * toRate) / fromRate).toInt())
        val out = ShortArray(outLength)
        val ratio = fromRate.toDouble() / toRate.toDouble()
        val lastIdx = samples.size - 1

        for (i in 0 until outLength) {
            val srcPos = i * ratio
            val idx0 = srcPos.toInt().coerceIn(0, lastIdx)
            val idx1 = min(idx0 + 1, lastIdx)
            val frac = srcPos - idx0
            val interpolated = samples[idx0] * (1.0 - frac) + samples[idx1] * frac
            out[i] = interpolated.toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
        return out
    }

    private fun decodeToMonoPcm16(
        bytes: ByteArray,
        offset: Int,
        length: Int,
        audioFormat: Int,
        numChannels: Int,
        bitsPerSample: Int,
    ): ShortArray {
        val bytesPerSample = max(1, bitsPerSample / 8)
        val frameStride = bytesPerSample * numChannels
        val frameCount = length / frameStride
        if (frameCount <= 0) return ShortArray(0)

        val mono = ShortArray(frameCount)
        val bb = ByteBuffer.wrap(bytes, offset, frameCount * frameStride).order(ByteOrder.LITTLE_ENDIAN)

        for (f in 0 until frameCount) {
            var acc = 0L
            for (ch in 0 until numChannels) {
                val sample16: Int = when {
                    audioFormat == 1 && bitsPerSample == 16 -> bb.short.toInt()
                    audioFormat == 1 && bitsPerSample == 8 -> ((bb.get().toInt() and 0xFF) - 128) shl 8
                    audioFormat == 3 && bitsPerSample == 32 -> {
                        val v = bb.float.coerceIn(-1f, 1f)
                        (v * 32767f).toInt()
                    }
                    else -> {
                        // Lewati format tidak umum secara aman
                        for (b in 0 until bytesPerSample) bb.get()
                        0
                    }
                }
                acc += sample16
            }
            mono[f] = (acc / numChannels).toInt()
                .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                .toShort()
        }
        return mono
    }

    private fun writePcm16LE(out: BufferedOutputStream, samples: ShortArray) {
        val chunkBytes = ByteArray(min(samples.size * 2, 16 * 1024))
        var sampleIdx = 0
        while (sampleIdx < samples.size) {
            var bytePos = 0
            while (sampleIdx < samples.size && bytePos + 1 < chunkBytes.size) {
                val s = samples[sampleIdx++].toInt()
                chunkBytes[bytePos++] = (s and 0xFF).toByte()
                chunkBytes[bytePos++] = ((s ushr 8) and 0xFF).toByte()
            }
            out.write(chunkBytes, 0, bytePos)
        }
    }

    private fun writeSilencePcm16(out: BufferedOutputStream, frames: Int) {
        val zeroBuf = ByteArray(4096)
        var remainingBytes = frames * 2
        while (remainingBytes > 0) {
            val toWrite = min(remainingBytes, zeroBuf.size)
            out.write(zeroBuf, 0, toWrite)
            remainingBytes -= toWrite
        }
    }

    private fun writeWavHeader(file: File, sampleRate: Int, dataBytes: Long) {
        val channels = 1
        val bitsPerSample = 16
        val byteRate = sampleRate * channels * (bitsPerSample / 8)
        val blockAlign = channels * (bitsPerSample / 8)
        val riffChunkSize = (36L + dataBytes).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
        val safeDataSize = dataBytes.coerceAtMost(Int.MAX_VALUE.toLong()).toInt()

        val header = ByteBuffer.allocate(WAV_HEADER_SIZE).order(ByteOrder.LITTLE_ENDIAN)
        header.put("RIFF".toByteArray(Charsets.US_ASCII))
        header.putInt(riffChunkSize)
        header.put("WAVE".toByteArray(Charsets.US_ASCII))
        header.put("fmt ".toByteArray(Charsets.US_ASCII))
        header.putInt(16) // PCM fmt chunk size
        header.putShort(1) // AudioFormat = 1 (PCM)
        header.putShort(channels.toShort())
        header.putInt(sampleRate)
        header.putInt(byteRate)
        header.putShort(blockAlign.toShort())
        header.putShort(bitsPerSample.toShort())
        header.put("data".toByteArray(Charsets.US_ASCII))
        header.putInt(safeDataSize)

        RandomAccessFile(file, "rw").use { raf ->
            raf.seek(0)
            raf.write(header.array())
        }
    }

    private fun framesToMs(frames: Long, sampleRate: Int): Int {
        if (sampleRate <= 0 || frames <= 0L) return 0
        return ((frames * 1000L) / sampleRate).toInt()
    }

    private fun readAscii(bytes: ByteArray, offset: Int, len: Int): String {
        return String(bytes, offset, len, Charsets.US_ASCII)
    }

    private fun readShortLE(bytes: ByteArray, offset: Int): Short {
        val lo = bytes[offset].toInt() and 0xFF
        val hi = bytes[offset + 1].toInt() and 0xFF
        return ((hi shl 8) or lo).toShort()
    }

    private fun readIntLE(bytes: ByteArray, offset: Int): Int {
        val b0 = bytes[offset].toInt() and 0xFF
        val b1 = bytes[offset + 1].toInt() and 0xFF
        val b2 = bytes[offset + 2].toInt() and 0xFF
        val b3 = bytes[offset + 3].toInt() and 0xFF
        return b0 or (b1 shl 8) or (b2 shl 16) or (b3 shl 24)
    }
}
