import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';
import 'package:eye_lens/features/ocr/reading_order/vertical_text_detector.dart';
import 'package:eye_lens/features/speech/models/text_formatter_models.dart';

/// Hasil segmentasi satu strip vertikal menjadi kotak-kotak karakter tegak
/// dari atas ke bawah dalam koordinat citra sumber.
class StackedVerticalStripSegmentation {
  final Rect stripRect;
  final List<Rect> glyphRects;
  final ui.Color backgroundColor;

  const StackedVerticalStripSegmentation({
    required this.stripRect,
    required this.glyphRects,
    required this.backgroundColor,
  });
}

/// Slot horizontal satu karakter pada kanvas sementara yang dikirim ke OCR.
class HorizontalGlyphSlot {
  final Rect originalRect;
  final double canvasLeft;
  final double canvasRight;

  const HorizontalGlyphSlot({
    required this.originalRect,
    required this.canvasLeft,
    required this.canvasRight,
  });

  double get canvasCenterX => (canvasLeft + canvasRight) / 2;
}

/// Kanvas horizontal sementara hasil penyusunan ulang karakter vertikal tegak.
class HorizontalStripCanvas {
  final Uint8List pngBytes;
  final Size size;
  final List<HorizontalGlyphSlot> slots;
  final double gapX;

  const HorizontalStripCanvas({
    required this.pngBytes,
    required this.size,
    required this.slots,
    required this.gapX,
  });
}

/// Helper murni untuk menangani teks vertikal bertumpuk (seperti papan `D/O/R/O/N/G`)
/// tanpa memodifikasi plugin native `mobile_ocr`.
///
/// Latar belakang:
/// Detektor DBNet sering membungkus huruf bertumpuk vertikal menjadi satu kotak
/// tinggi (`height / width >= 1.5`). Plugin `mobile_ocr` memutar kotak semacam itu
/// 90° sebelum masuk recognizer sehingga huruf yang sebenarnya tegak menjadi rebah
/// dan gagal dikenali (atau confidence jatuh di bawah ambang).
///
/// Strategi:
/// 1. Hanya aktif untuk kotak vertikal tinggi yang kosong atau gagal/ber-confidence
///    rendah di pass pertama — sehingga punggung buku miring 90° (yang sudah terbaca
///    baik di pass pertama) dan dokumen horizontal normal tidak tersentuh.
/// 2. Memisahkan setiap huruf tegak berdasarkan proyeksi horizontal (mengabaikan
///    garis bingkai vertikal di tepi papan seperti pada papan `DORONG`).
/// 3. Menyusun ulang huruf-huruf tegak ke satu strip horizontal bersih agar
///    recognizer PP-OCRv5 membacanya dalam kondisi tegak, lalu memetakan setiap
///    karakter kembali ke posisi vertikal aslinya sebagai baris terpisah (`D`, `O`,
///    `R`, `O`, `N`, `G`).
class StackedVerticalOcrHelper {
  const StackedVerticalOcrHelper._();

  /// Ambang rasio tinggi/lebar yang memicu rotasi 90° di `mobile_ocr/ImageUtils.kt`.
  static const double verticalAspectThreshold = 1.5;

  /// Batas jumlah strip kandidat yang diproses agar waktu inferensi tetap terkendali.
  static const int maxCandidateStrips = 4;

  /// Tinggi target normalisasi tiap huruf pada kanvas horizontal sementara.
  static const double targetGlyphHeight = 64.0;

  /// Jarak horizontal antar huruf pada kanvas sementara (~0.19x tinggi huruf).
  static const double canvasGapX = 12.0;

  /// Padding latar bersih di sekeliling strip agar DBNet tidak memotong tepi huruf.
  static const double canvasPaddingX = 48.0;
  static const double canvasPaddingY = 32.0;
  static final RegExp _shortAlphaFragmentRegex = RegExp(r'^[A-Za-z]{1,4}$');

  /// Mengecek apakah seluruh hasil pass 1 merupakan pecahan pendek (1–4 huruf
  /// alfabet murni, kotak tidak melebar horizontal) yang kemungkinan berasal
  /// dari satu papan huruf vertikal bertumpuk (mis. `DO / RON / N / G`).
  ///
  /// Empat pagar ketat mencegah false positive pada struk angka (`10`, `2x`),
  /// nomor urut (`1.`, `2.`), tabel hari (`Sen`, `Sel`, `Rab`), maupun soal
  /// pilihan ganda yang berdampingan dengan teks kalimat normal.
  static bool looksLikeFragmentedVerticalColumn(List<OcrLineData> pass1Lines) {
    if (pass1Lines.length < 2 || pass1Lines.length > 8) return false;

    var hasMultiCharFragment = false;
    var tallOrSquareCount = 0;

    for (final line in pass1Lines) {
      final trimmed = line.text.trim();
      if (!_shortAlphaFragmentRegex.hasMatch(trimmed)) {
        return false;
      }
      if (trimmed.length >= 2) {
        hasMultiCharFragment = true;
      }
      final box = line.boundingBox;
      if (box.width > 0 && box.height / box.width >= 0.85) {
        tallOrSquareCount++;
      }
    }

    if (!hasMultiCharFragment) return false;
    return tallOrSquareCount * 2 >= pass1Lines.length;
  }

  /// Memilih kandidat strip vertikal dari daftar region detektor dan hasil pass 1.
  ///
  /// Hanya region vertikal tinggi yang belum terbaca baik di pass 1 yang masuk
  /// kandidat; kotak yang sudah punya teks ber-confidence tinggi atau sudah menjadi
  /// kolom karakter vertikal valid dilewati.
  static List<Rect> selectCandidateStrips({
    required List<Rect> detectedRegions,
    required List<OcrLineData> pass1Lines,
    required Size imageSize,
  }) {
    if (imageSize.width <= 0 || imageSize.height <= 0) return const [];

    final existingVerticalColumns = VerticalTextDetector.characterColumns(
      pass1Lines,
    );
    final existingVerticalLines = <OcrLineData>{
      for (final col in existingVerticalColumns) ...col,
    };

    final candidates = <Rect>[];

    // 1. Region detektor tunggal yang tinggi (height / width >= 1.5)
    for (final rawRegion in detectedRegions) {
      final region = _clampRect(rawRegion, imageSize);
      if (region.width < 10 || region.height < 24) continue;
      if (region.height / region.width < verticalAspectThreshold) continue;
      if (_isWellRecognizedInPass1(
        region: region,
        pass1Lines: pass1Lines,
        existingVerticalLines: existingVerticalLines,
      )) {
        continue;
      }
      candidates.add(region);
    }

    // 2. Jika detektor memecah huruf menjadi beberapa kotak vertikal yang sejajar
    // namun gagal di pass 1 (kosong), gabungkan menjadi satu strip kandidat.
    final missedRegions = <Rect>[];
    for (final rawRegion in detectedRegions) {
      final region = _clampRect(rawRegion, imageSize);
      if (region.width < 6 || region.height < 8) continue;
      final alreadyCovered = candidates.any(
        (c) => c.inflate(4).contains(region.center),
      );
      if (alreadyCovered) continue;
      final overlapping = _linesInsideRegion(region, pass1Lines);
      if (overlapping.isEmpty) {
        missedRegions.add(region);
      }
    }
    if (missedRegions.length >= 2) {
      for (final merged in _groupVerticallyAlignedRegions(missedRegions)) {
        if (merged.height / math.max(1.0, merged.width) >=
            verticalAspectThreshold) {
          candidates.add(merged);
        }
      }
    }

    // 3. Jika pass 1 memecah papan huruf vertikal menjadi beberapa potongan
    // pendek tumpang tindih (mis. DO / RON / N / G) yang lolos 4 pagar ketat,
    // gabungkan kotak potongan sejajar menjadi 1 strip kandidat untuk di-segment ulang.
    if (candidates.isEmpty && looksLikeFragmentedVerticalColumn(pass1Lines)) {
      final fragmentRects = [
        for (final line in pass1Lines) _clampRect(line.boundingBox, imageSize),
      ].where((r) => r.width >= 6 && r.height >= 8).toList();
      if (fragmentRects.length >= 2) {
        for (final merged in _groupVerticallyAlignedRegions(fragmentRects)) {
          if (merged.height / math.max(1.0, merged.width) >=
              verticalAspectThreshold) {
            final padY = merged.height * 0.04;
            final padded = _clampRect(
              Rect.fromLTRB(
                merged.left,
                merged.top - padY,
                merged.right,
                merged.bottom + padY,
              ),
              imageSize,
            );
            candidates.add(padded);
          }
        }
      }
    }

    if (candidates.isEmpty) return const [];

    // Gabungkan kandidat yang tumpang tindih kuat dan batasi jumlahnya.
    final deduplicated = _deduplicateOverlapping(candidates)
      ..sort(
        (a, b) => (b.width * b.height).compareTo(a.width * a.height),
      );
    return deduplicated.take(maxCandidateStrips).toList(growable: false);
  }

  /// Pencarian fallback di seluruh citra bila pass 1 benar-benar kosong DAN
  /// detektor tidak mengembalikan kandidat strip vertikal sama sekali.
  ///
  /// Mencari satu pita kolom vertikal kontras tinggi (misalnya papan `DORONG`
  /// berukuran besar di tengah foto). Mengembalikan daftar kosong pada gambar
  /// polos / tanpa pola huruf bertumpuk.
  static List<Rect> findWholeImageVerticalStrips({
    required Uint8List rgba,
    required int width,
    required int height,
  }) {
    if (width < 24 || height < 48 || rgba.length < width * height * 4) {
      return const [];
    }

    // Cari kolom dengan transisi kontras vertikal tinggi (ciri huruf bertumpuk).
    // Papan seperti DORONG punya area terang/gelap vertikal dengan variasi
    // intensitas kuat di sepanjang sumbu Y.
    final step = math.max(1, math.min(width, height) ~/ 240);
    final sw = width ~/ step;
    final sh = height ~/ step;
    if (sw < 16 || sh < 24) return const [];

    final gray = Uint8List(sw * sh);
    for (var y = 0; y < sh; y++) {
      final sy = y * step;
      for (var x = 0; x < sw; x++) {
        final sx = x * step;
        final idx = (sy * width + sx) * 4;
        final l =
            (0.299 * rgba[idx] +
                    0.587 * rgba[idx + 1] +
                    0.114 * rgba[idx + 2])
                .round();
        gray[y * sw + x] = l.clamp(0, 255);
      }
    }

    // Hitung variasi vertikal (jumlah tepi kuat sepanjang Y) per kolom X.
    final colEdgeEnergy = Float64List(sw);
    for (var x = 0; x < sw; x++) {
      var strongEdges = 0.0;
      for (var y = 1; y < sh; y++) {
        final diff = (gray[y * sw + x] - gray[(y - 1) * sw + x]).abs();
        if (diff >= 35) {
          strongEdges += 1.0;
        }
      }
      colEdgeEnergy[x] = strongEdges;
    }

    final maxEnergy = colEdgeEnergy.reduce(math.max);
    // Minimal harus ada cukup banyak tepi horizontal (minimal ~2 huruf -> >= 4 tepi).
    if (maxEnergy < 4.0) return const [];

    final threshold = math.max(4.0, maxEnergy * 0.35);
    final runs = <(int, int)>[];
    var runStart = -1;
    for (var x = 0; x < sw; x++) {
      if (colEdgeEnergy[x] >= threshold) {
        if (runStart < 0) runStart = x;
      } else if (runStart >= 0) {
        runs.add((runStart, x - 1));
        runStart = -1;
      }
    }
    if (runStart >= 0) runs.add((runStart, sw - 1));

    // Gabungkan celah kecil di dalam satu kolom huruf (misal ruang tengah huruf O/N).
    final mergedRuns = <(int, int)>[];
    final maxGapCols = math.max(2, (sw * 0.04).round());
    for (final run in runs) {
      if (mergedRuns.isEmpty || run.$1 - mergedRuns.last.$2 > maxGapCols) {
        mergedRuns.add(run);
      } else {
        mergedRuns[mergedRuns.length - 1] = (mergedRuns.last.$1, run.$2);
      }
    }

    final candidates = <Rect>[];
    for (final run in mergedRuns) {
      final runW = (run.$2 - run.$1 + 1) * step;
      if (runW < 12 || runW > width * 0.65) continue;
      final pad = math.max(12, (runW * 0.30).round());
      final left = math.max(0, run.$1 * step - pad).toDouble();
      final right = math.min(width, (run.$2 + 1) * step + pad).toDouble();
      final rect = Rect.fromLTRB(left, 0, right, height.toDouble());
      if (rect.height / math.max(1.0, rect.width) >= verticalAspectThreshold) {
        candidates.add(rect);
      }
    }

    candidates.sort(
      (a, b) => (b.width * b.height).compareTo(a.width * a.height),
    );
    return candidates.take(2).toList(growable: false);
  }

  /// Memisahkan satu strip vertikal menjadi daftar kotak huruf tegak (atas -> bawah).
  ///
  /// Secara otomatis menangani teks gelap-di-terang maupun terang-di-gelap, dan
  /// mengabaikan garis bingkai vertikal menerus di tepi kiri/kanan papan.
  static StackedVerticalStripSegmentation? segmentVerticalStrip({
    required Uint8List rgba,
    required int imageWidth,
    required int imageHeight,
    required Rect stripRect,
  }) {
    if (imageWidth <= 0 ||
        imageHeight <= 0 ||
        rgba.length < imageWidth * imageHeight * 4) {
      return null;
    }

    final left = stripRect.left.floor().clamp(0, imageWidth - 1);
    final top = stripRect.top.floor().clamp(0, imageHeight - 1);
    final right = stripRect.right.ceil().clamp(left + 1, imageWidth);
    final bottom = stripRect.bottom.ceil().clamp(top + 1, imageHeight);
    final w = right - left;
    final h = bottom - top;
    if (w < 8 || h < 20) return null;

    // 1. Ekstrak luminansi + histogram 256 bin
    final gray = Uint8List(w * h);
    final histogram = Int32List(256);
    for (var y = 0; y < h; y++) {
      final srcRow = (top + y) * imageWidth + left;
      final dstRow = y * w;
      for (var x = 0; x < w; x++) {
        final p = (srcRow + x) * 4;
        final lum =
            (0.299 * rgba[p] + 0.587 * rgba[p + 1] + 0.114 * rgba[p + 2])
                .round()
                .clamp(0, 255);
        gray[dstRow + x] = lum;
        histogram[lum]++;
      }
    }

    // 2. Threshold Otsu + verifikasi kontras nyata
    // Otsu membagi kelas bawah [0..otsu] dan kelas atas [otsu+1..255],
    // sehingga pembanding harus `<= otsu` agar citra 2-warna murni (misal
    // hitam #000000 di atas putih #FFFFFF) tetap terpisah dengan benar.
    final otsu = _otsuThreshold(histogram, w * h);
    var darkCount = 0;
    var lightCount = 0;
    var darkSum = 0.0;
    var lightSum = 0.0;
    for (var i = 0; i < gray.length; i++) {
      final v = gray[i];
      if (v <= otsu) {
        darkCount++;
        darkSum += v;
      } else {
        lightCount++;
        lightSum += v;
      }
    }
    if (darkCount == 0 || lightCount == 0) return null;
    final darkMean = darkSum / darkCount;
    final lightMean = lightSum / lightCount;
    if ((lightMean - darkMean).abs() < 28.0) {
      // Kontras terlalu rendah (permukaan polos / bayangan halus)
      return null;
    }

    // Polaritas: tinta teks umumnya kelas minoritas (< 50% area kotak).
    final fgIsDark = darkCount <= lightCount;

    // Hitung warna latar rata-rata untuk kanvas horizontal sementara.
    var bgR = 0.0;
    var bgG = 0.0;
    var bgB = 0.0;
    var bgCount = 0;
    final mask = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      final srcRow = (top + y) * imageWidth + left;
      final dstRow = y * w;
      for (var x = 0; x < w; x++) {
        final v = gray[dstRow + x];
        final isFg = fgIsDark ? v <= otsu : v > otsu;
        if (isFg) {
          mask[dstRow + x] = 1;
        } else {
          final p = (srcRow + x) * 4;
          bgR += rgba[p];
          bgG += rgba[p + 1];
          bgB += rgba[p + 2];
          bgCount++;
        }
      }
    }
    final bgColor = bgCount > 0
        ? ui.Color.fromARGB(
            255,
            (bgR / bgCount).round().clamp(0, 255),
            (bgG / bgCount).round().clamp(0, 255),
            (bgB / bgCount).round().clamp(0, 255),
          )
        : (fgIsDark ? const ui.Color(0xFFFFFFFF) : const ui.Color(0xFF000000));

    // 3. Hapus garis bingkai / tepi vertikal panjang memakai connected components.
    // Pendekatan ini bekerja meskipun papan foto sedikit miring (1°–15°) dan
    // tidak pernah memotong batang vertikal huruf seperti D, R, atau N.
    _removeTallBorderComponents(mask: mask, width: w, height: h);

    // 4. Proyeksi horizontal (kepadatan tinta per baris Y pada mask bersih)
    final rowDensity = Float64List(h);
    var maxRowDensity = 0.0;
    for (var y = 0; y < h; y++) {
      var fgInRow = 0;
      final rowOff = y * w;
      for (var x = 0; x < w; x++) {
        if (mask[rowOff + x] == 1) fgInRow++;
      }
      final d = fgInRow / w;
      rowDensity[y] = d;
      if (d > maxRowDensity) maxRowDensity = d;
    }
    if (maxRowDensity < 0.05) return null;

    final rowInkThreshold = math.max(0.025, maxRowDensity * 0.08);
    final rawRuns = <(int, int)>[];
    var yStart = -1;
    for (var y = 0; y < h; y++) {
      final hasInk =
          rowDensity[y] >= rowInkThreshold && (rowDensity[y] * w) >= 2.0;
      if (hasInk) {
        if (yStart < 0) yStart = y;
      } else if (yStart >= 0) {
        rawRuns.add((yStart, y - 1));
        yStart = -1;
      }
    }
    if (yStart >= 0) rawRuns.add((yStart, h - 1));
    if (rawRuns.isEmpty) return null;

    // Gabungkan celah 1-2px yang hanya gangguan scanline di dalam satu huruf.
    final tinyGap = math.max(1, (h * 0.005).floor());
    final mergedRuns = <(int, int)>[];
    for (final run in rawRuns) {
      if (mergedRuns.isEmpty || run.$1 - mergedRuns.last.$2 > tinyGap) {
        mergedRuns.add(run);
      } else {
        mergedRuns[mergedRuns.length - 1] = (mergedRuns.last.$1, run.$2);
      }
    }

    // 5. Bentuk kotak ketat per huruf dalam koordinat citra asli.
    // Skala minimum relatif terhadap lebar strip sendiri (bukan ukuran absolut
    // terhadap gambar), sehingga teks kecil tetap terdeteksi dan hanya debu 1-2px
    // yang diabaikan.
    final minGlyphH = math.max(3, (w * 0.10).floor());
    final glyphRects = <Rect>[];
    for (final run in mergedRuns) {
      final runH = run.$2 - run.$1 + 1;
      if (runH < minGlyphH) continue;

      // Cari rentang X utama di dalam Y-run (abaikan noda terpisah di tepi luar
      // yang berjarak cukup jauh dari tubuh utama huruf).
      final xRange = _tightenHorizontalRun(
        mask: mask,
        width: w,
        yStart: run.$1,
        yEnd: run.$2,
      );
      if (xRange == null) continue;
      final minX = xRange.$1;
      final maxX = xRange.$2;
      final glyphW = maxX - minX + 1;
      if (glyphW < 2) continue;

      // Abaikan garis horizontal tipis penuh (misal batas atas/bawah papan).
      if (runH < glyphW * 0.18 && glyphW > w * 0.75) {
        continue;
      }

      glyphRects.add(
        Rect.fromLTRB(
          (left + minX).toDouble(),
          (top + run.$1).toDouble(),
          (left + maxX + 1).toDouble(),
          (top + run.$2 + 1).toDouble(),
        ),
      );
    }

    if (glyphRects.length < 2) return null;

    // Validasi bahwa segmen memang menyerupai tumpukan karakter (bukan deretan
    // garis horizontal panjang yang terpotong).
    final aspectRatios =
        glyphRects.map((r) => r.height / math.max(1.0, r.width)).toList()
          ..sort();
    final medianAspect = aspectRatios[aspectRatios.length ~/ 2];
    if (medianAspect < 0.35 || medianAspect > 4.0) {
      return null;
    }

    return StackedVerticalStripSegmentation(
      stripRect: Rect.fromLTRB(
        left.toDouble(),
        top.toDouble(),
        right.toDouble(),
        bottom.toDouble(),
      ),
      glyphRects: List.unmodifiable(glyphRects),
      backgroundColor: bgColor,
    );
  }

  /// Menyusun potongan-potongan huruf tegak dari [segmentation] ke dalam satu
  /// kanvas horizontal bersih (PNG) agar PP-OCRv5 membacanya dalam orientasi 0°.
  static Future<HorizontalStripCanvas?> buildHorizontalCanvas({
    required ui.Image sourceImage,
    required StackedVerticalStripSegmentation segmentation,
  }) async {
    final glyphs = segmentation.glyphRects;
    if (glyphs.isEmpty) return null;

    final drawWidths = <double>[];
    for (final rect in glyphs) {
      final scale = targetGlyphHeight / math.max(1.0, rect.height);
      final w = (rect.width * scale).clamp(14.0, targetGlyphHeight * 1.6);
      drawWidths.add(w);
    }

    final contentWidth =
        drawWidths.fold<double>(0, (sum, w) => sum + w) +
        canvasGapX * math.max(0, glyphs.length - 1);
    final totalWidth = (contentWidth + canvasPaddingX * 2).ceil();
    final totalHeight = (targetGlyphHeight + canvasPaddingY * 2).ceil();
    if (totalWidth <= 0 || totalHeight <= 0) return null;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, totalWidth.toDouble(), totalHeight.toDouble()),
      ui.Paint()..color = segmentation.backgroundColor,
    );

    final paint = ui.Paint()..filterQuality = ui.FilterQuality.high;
    final slots = <HorizontalGlyphSlot>[];
    var cursorX = canvasPaddingX;
    for (var i = 0; i < glyphs.length; i++) {
      final src = glyphs[i];
      final dstW = drawWidths[i];
      final dst = Rect.fromLTWH(cursorX, canvasPaddingY, dstW, targetGlyphHeight);
      canvas.drawImageRect(sourceImage, src, dst, paint);
      slots.add(
        HorizontalGlyphSlot(
          originalRect: src,
          canvasLeft: dst.left,
          canvasRight: dst.right,
        ),
      );
      cursorX += dstW + canvasGapX;
    }

    ui.Picture? picture;
    ui.Image? rendered;
    try {
      picture = recorder.endRecording();
      rendered = await picture.toImage(totalWidth, totalHeight);
      final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return null;
      return HorizontalStripCanvas(
        pngBytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        size: Size(totalWidth.toDouble(), totalHeight.toDouble()),
        slots: List.unmodifiable(slots),
        gapX: canvasGapX,
      );
    } finally {
      rendered?.dispose();
      picture?.dispose();
    }
  }

  /// Memetakan hasil pengenalan OCR dari [canvas] horizontal kembali ke daftar
  /// [OcrLine] individual pada koordinat vertikal aslinya (atas ke bawah).
  static List<OcrLine> mapHorizontalRecognitionToVerticalLines({
    required OcrPage recognizedCanvas,
    required HorizontalStripCanvas canvas,
  }) {
    final slots = canvas.slots;
    if (slots.isEmpty || recognizedCanvas.blocks.isEmpty) return const [];

    // Kumpulkan semua karakter non-spasi beserta posisi X-nya pada kanvas.
    final recognizedChars = <_PositionedChar>[];
    final sortedLines = recognizedCanvas.blocks
        .expand((b) => b.lines)
        .where((l) => l.text.trim().isNotEmpty)
        .toList()
      ..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));

    for (final line in sortedLines) {
      if (line.characters.isNotEmpty) {
        final nonEmpty = line.characters
            .where((c) => c.text.trim().isNotEmpty)
            .toList()
          ..sort((a, b) => a.boundingBox.center.dx.compareTo(b.boundingBox.center.dx));
        for (final ch in nonEmpty) {
          recognizedChars.add(
            _PositionedChar(
              text: ch.text.trim(),
              centerX: ch.boundingBox.center.dx,
              confidence: ch.confidence ?? line.confidence,
            ),
          );
        }
      } else {
        final compact = line.text.replaceAll(RegExp(r'\s+'), '');
        if (compact.isEmpty) continue;
        final box = line.boundingBox;
        final step = box.width / compact.length;
        for (var i = 0; i < compact.length; i++) {
          recognizedChars.add(
            _PositionedChar(
              text: compact[i],
              centerX: box.left + (i + 0.5) * step,
              confidence: line.confidence,
            ),
          );
        }
      }
    }

    if (recognizedChars.isEmpty) return const [];
    recognizedChars.sort((a, b) => a.centerX.compareTo(b.centerX));

    // Pemetaan 1-ke-1 paling akurat bila jumlah karakter sama persis dengan slot.
    if (recognizedChars.length == slots.length) {
      return [
        for (var i = 0; i < slots.length; i++)
          OcrLine(
            text: recognizedChars[i].text,
            boundingBox: slots[i].originalRect,
            angle: 0,
            confidence: recognizedChars[i].confidence,
            elements: [
              OcrWord(
                text: recognizedChars[i].text,
                boundingBox: slots[i].originalRect,
                confidence: recognizedChars[i].confidence,
              ),
            ],
          ),
      ];
    }

    // Pemetaan spasial: kaitkan tiap karakter ke slot terdekat pada sumbu X.
    final slotBuckets = List<List<_PositionedChar>>.generate(
      slots.length,
      (_) => [],
    );
    final halfGap = canvas.gapX * 0.75;
    for (final ch in recognizedChars) {
      var bestSlot = -1;
      var bestDistance = double.infinity;
      for (var i = 0; i < slots.length; i++) {
        final slot = slots[i];
        final withinBounds =
            ch.centerX >= slot.canvasLeft - halfGap &&
            ch.centerX <= slot.canvasRight + halfGap;
        final dist = (ch.centerX - slot.canvasCenterX).abs();
        if (withinBounds && dist < bestDistance) {
          bestDistance = dist;
          bestSlot = i;
        }
      }
      if (bestSlot >= 0) {
        slotBuckets[bestSlot].add(ch);
      }
    }

    final result = <OcrLine>[];
    for (var i = 0; i < slots.length; i++) {
      final chars = slotBuckets[i];
      if (chars.isEmpty) continue;
      final text = chars.map((c) => c.text).join();
      final confidences = chars
          .map((c) => c.confidence)
          .whereType<double>()
          .toList();
      final avgConf = confidences.isEmpty
          ? null
          : confidences.reduce((a, b) => a + b) / confidences.length;
      result.add(
        OcrLine(
          text: text,
          boundingBox: slots[i].originalRect,
          angle: 0,
          confidence: avgConf,
          elements: [
            OcrWord(
              text: text,
              boundingBox: slots[i].originalRect,
              confidence: avgConf,
            ),
          ],
        ),
      );
    }
    return result;
  }

  /// Memutuskan apakah hasil pemulihan vertikal bertumpuk lebih baik dibanding
  /// hasil pass 1 pada wilayah [stripRect].
  static bool shouldAcceptRecovery({
    required List<OcrLine> recoveredLines,
    required List<OcrLineData> existingLinesInStrip,
  }) {
    if (recoveredLines.isEmpty) return false;

    final recoveredChars = recoveredLines
        .map((l) => l.text.replaceAll(RegExp(r'\s+'), '').length)
        .fold<int>(0, (sum, n) => sum + n);
    if (recoveredChars < 2) return false;

    if (existingLinesInStrip.isEmpty) return true;

    final existingChars = existingLinesInStrip
        .map((l) => l.text.replaceAll(RegExp(r'\s+'), '').length)
        .fold<int>(0, (sum, n) => sum + n);
    final recoveredConf = _averageConfidence(
      recoveredLines.map((l) => l.confidence),
    );
    final existingConf = _averageConfidence(
      existingLinesInStrip.map((l) => l.confidence),
    );

    if (existingChars == 0) return true;
    if (recoveredConf >= 0.7 && existingConf < 0.7) return true;
    if (recoveredChars > existingChars && recoveredConf >= existingConf - 0.05) {
      return true;
    }
    return recoveredConf > existingConf + 0.12 &&
        recoveredChars >= existingChars;
  }

  /// Menggabungkan hasil pemulihan vertikal ke [basePage]: mengganti blok yang
  /// berada di dalam [replacedStrips] atau bertumpuk kuat dengan [recoveredLines]
  /// (mencegah huruf ganda seperti `D O D R O N G`), sambil mempertahankan blok
  /// lain di luar strip secara utuh.
  static OcrPage mergeIntoPage({
    required OcrPage basePage,
    required List<Rect> replacedStrips,
    required List<OcrLine> recoveredLines,
  }) {
    if (recoveredLines.isEmpty) return basePage;

    final dedupedRecovered = _deduplicateRecoveredLines(recoveredLines);
    if (dedupedRecovered.isEmpty) return basePage;

    final keptBlocks = <OcrBlock>[];
    for (final block in basePage.blocks) {
      final retainedLines = block.lines.where((line) {
        final box = line.boundingBox;
        final center = box.center;
        final insideStrip = replacedStrips.any(
          (strip) =>
              strip.inflate(4).contains(center) ||
              _overlapRatio(box, strip) >= 0.35,
        );
        if (insideStrip) return false;
        final overlapsRecovered = dedupedRecovered.any(
          (rec) => _overlapRatio(box, rec.boundingBox) >= 0.35,
        );
        return !overlapsRecovered;
      }).toList();
      if (retainedLines.isEmpty) continue;
      final bounds = retainedLines
          .map((l) => l.boundingBox)
          .reduce((a, b) => a.expandToInclude(b));
      keptBlocks.add(
        OcrBlock(
          text: retainedLines.map((l) => l.text).join('\n'),
          boundingBox: bounds,
          lines: retainedLines,
        ),
      );
    }

    for (final line in dedupedRecovered) {
      keptBlocks.add(
        OcrBlock(
          text: line.text,
          boundingBox: line.boundingBox,
          lines: [line],
        ),
      );
    }

    return OcrPage(blocks: keptBlocks);
  }

  static List<OcrLine> _deduplicateRecoveredLines(List<OcrLine> lines) {
    if (lines.length <= 1) return lines;
    final kept = <OcrLine>[];
    for (final candidate in lines) {
      var replacedIndex = -1;
      var duplicateFound = false;
      for (var i = 0; i < kept.length; i++) {
        if (_overlapRatio(kept[i].boundingBox, candidate.boundingBox) >= 0.35) {
          duplicateFound = true;
          final keptConf = kept[i].confidence ?? 0.0;
          final candConf = candidate.confidence ?? 0.0;
          if (candConf > keptConf) {
            replacedIndex = i;
          }
          break;
        }
      }
      if (!duplicateFound) {
        kept.add(candidate);
      } else if (replacedIndex >= 0) {
        kept[replacedIndex] = candidate;
      }
    }
    return kept;
  }

  static double _overlapRatio(Rect a, Rect b) {
    final inter = a.intersect(b);
    if (inter.width <= 0 || inter.height <= 0) return 0.0;
    final minArea = math.min(a.width * a.height, b.width * b.height);
    if (minArea <= 0) return 0.0;
    return (inter.width * inter.height) / minArea;
  }

  static bool _isWellRecognizedInPass1({
    required Rect region,
    required List<OcrLineData> pass1Lines,
    required Set<OcrLineData> existingVerticalLines,
  }) {
    final inside = _linesInsideRegion(region, pass1Lines);
    if (inside.isEmpty) return false;

    // Jika sudah dikenali sebagai kolom karakter vertikal valid di pass 1,
    // biarkan apa adanya.
    final verticalHits = inside
        .where((l) => existingVerticalLines.contains(l))
        .length;
    if (verticalHits >= 2 && verticalHits == inside.length) {
      return true;
    }

    // Punggung buku miring 90° biasanya sudah dibaca pass 1 dengan confidence
    // tinggi (>= 0.78) dan beberapa karakter.
    final avgConf = _averageConfidence(inside.map((l) => l.confidence));
    final charCount = inside
        .map((l) => l.text.replaceAll(RegExp(r'\s+'), '').length)
        .fold<int>(0, (sum, n) => sum + n);
    return avgConf >= 0.78 && charCount >= 2;
  }

  static List<OcrLineData> _linesInsideRegion(
    Rect region,
    List<OcrLineData> lines,
  ) {
    final inflated = region.inflate(4);
    return lines
        .where((line) => inflated.contains(line.boundingBox.center))
        .toList(growable: false);
  }

  static List<Rect> _groupVerticallyAlignedRegions(List<Rect> regions) {
    final sorted = [...regions]..sort((a, b) => a.center.dx.compareTo(b.center.dx));
    final used = List<bool>.filled(sorted.length, false);
    final groups = <Rect>[];

    for (var i = 0; i < sorted.length; i++) {
      if (used[i]) continue;
      final anchor = sorted[i];
      final members = <Rect>[anchor];
      used[i] = true;
      final maxDx = math.max(anchor.width, anchor.height) * 0.75;
      for (var j = i + 1; j < sorted.length; j++) {
        if (used[j]) continue;
        final candidate = sorted[j];
        if ((candidate.center.dx - anchor.center.dx).abs() <= maxDx) {
          members.add(candidate);
          used[j] = true;
        }
      }
      if (members.length >= 2) {
        groups.add(members.reduce((a, b) => a.expandToInclude(b)));
      }
    }
    return groups;
  }

  static List<Rect> _deduplicateOverlapping(List<Rect> rects) {
    final result = <Rect>[];
    for (final rect in rects) {
      var merged = false;
      for (var i = 0; i < result.length; i++) {
        final inter = result[i].intersect(rect);
        if (inter.width > 0 && inter.height > 0) {
          final minArea = math.min(
            result[i].width * result[i].height,
            rect.width * rect.height,
          );
          final minW = math.min(result[i].width, rect.width);
          final sameColumnOverlap = minW > 0 && (inter.width / minW) >= 0.5;
          if ((minArea > 0 && (inter.width * inter.height) / minArea >= 0.5) ||
              sameColumnOverlap) {
            result[i] = result[i].expandToInclude(rect);
            merged = true;
            break;
          }
        }
      }
      if (!merged) result.add(rect);
    }
    return result;
  }

  static Rect _clampRect(Rect rect, Size bounds) {
    final left = rect.left.clamp(0.0, bounds.width);
    final top = rect.top.clamp(0.0, bounds.height);
    final right = rect.right.clamp(left, bounds.width);
    final bottom = rect.bottom.clamp(top, bounds.height);
    return Rect.fromLTRB(left, top, right, bottom);
  }

  static double _averageConfidence(Iterable<double?> confidences) {
    var sum = 0.0;
    var count = 0;
    for (final c in confidences) {
      if (c != null && c.isFinite) {
        sum += c;
        count++;
      }
    }
    return count == 0 ? 0.0 : sum / count;
  }

  /// Menghapus komponen terkoneksi yang merupakan garis bingkai/tepi vertikal
  /// menerus (tinggi > 55% tinggi strip, atau menempel tepi kiri/kanan dengan
  /// rasio tinggi-sempit) agar proyeksi horizontal huruf tetap bersih walau
  /// foto papan sedikit miring.
  static void _removeTallBorderComponents({
    required Uint8List mask,
    required int width,
    required int height,
  }) {
    final total = width * height;
    final visited = Uint8List(total);
    final queue = Int32List(total);
    final componentPixels = <int>[];

    for (var start = 0; start < total; start++) {
      if (mask[start] == 0 || visited[start] == 1) continue;

      componentPixels.clear();
      var head = 0;
      var tail = 0;
      queue[tail++] = start;
      visited[start] = 1;

      var minX = start % width;
      var maxX = minX;
      var minY = start ~/ width;
      var maxY = minY;

      while (head < tail) {
        final idx = queue[head++];
        componentPixels.add(idx);
        final cx = idx % width;
        final cy = idx ~/ width;
        if (cx < minX) minX = cx;
        if (cx > maxX) maxX = cx;
        if (cy < minY) minY = cy;
        if (cy > maxY) maxY = cy;

        // 4-connected neighbors (cukup cepat dan akurat untuk bingkai/huruf)
        if (cx > 0) {
          final n = idx - 1;
          if (mask[n] == 1 && visited[n] == 0) {
            visited[n] = 1;
            queue[tail++] = n;
          }
        }
        if (cx + 1 < width) {
          final n = idx + 1;
          if (mask[n] == 1 && visited[n] == 0) {
            visited[n] = 1;
            queue[tail++] = n;
          }
        }
        if (cy > 0) {
          final n = idx - width;
          if (mask[n] == 1 && visited[n] == 0) {
            visited[n] = 1;
            queue[tail++] = n;
          }
        }
        if (cy + 1 < height) {
          final n = idx + width;
          if (mask[n] == 1 && visited[n] == 0) {
            visited[n] = 1;
            queue[tail++] = n;
          }
        }
      }

      final ccW = maxX - minX + 1;
      final ccH = maxY - minY + 1;
      final touchesSideEdge = minX <= 1 || maxX >= width - 2;
      final isTallSpan = ccH > height * 0.55;
      final isSideEdgeArtifact =
          touchesSideEdge &&
          ccH > height * 0.20 &&
          ccW < width * 0.35 &&
          (ccH / math.max(1, ccW)) >= 2.2;

      if (isTallSpan || isSideEdgeArtifact) {
        for (final p in componentPixels) {
          mask[p] = 0;
        }
      }
    }
  }

  /// Menentukan rentang horizontal `(minX, maxX)` tubuh utama satu huruf pada
  /// pita baris `[yStart..yEnd]`, mengabaikan noda/tepi pintu terpisah jauh di
  /// tepi luar strip.
  static (int, int)? _tightenHorizontalRun({
    required Uint8List mask,
    required int width,
    required int yStart,
    required int yEnd,
  }) {
    final colCounts = Int32List(width);
    var totalFg = 0;
    for (var y = yStart; y <= yEnd; y++) {
      final rowOff = y * width;
      for (var x = 0; x < width; x++) {
        if (mask[rowOff + x] == 1) {
          colCounts[x]++;
          totalFg++;
        }
      }
    }
    if (totalFg < 4) return null;

    // Ekstrak X-run yang berisi tinta, gabungkan celah internal huruf (misal
    // celah tengah huruf H/N/O/U).
    final xRuns = <(int, int, int)>[]; // (start, end, pixelSum)
    var xStart = -1;
    var sum = 0;
    for (var x = 0; x < width; x++) {
      if (colCounts[x] > 0) {
        if (xStart < 0) xStart = x;
        sum += colCounts[x];
      } else if (xStart >= 0) {
        xRuns.add((xStart, x - 1, sum));
        xStart = -1;
        sum = 0;
      }
    }
    if (xStart >= 0) xRuns.add((xStart, width - 1, sum));
    if (xRuns.isEmpty) return null;

    // Gabungkan sub-run yang dekat (celah <= 8% lebar strip) agar bagian huruf
    // yang terputus tetap menyatu.
    final mergeGap = math.max(2, (width * 0.08).round());
    final merged = <(int, int, int)>[];
    for (final run in xRuns) {
      if (merged.isEmpty || run.$1 - merged.last.$2 > mergeGap) {
        merged.add(run);
      } else {
        final prev = merged.last;
        merged[merged.length - 1] = (prev.$1, run.$2, prev.$3 + run.$3);
      }
    }

    // Pilih run terpadat (tubuh huruf utama), lalu ikutkan run tetangga yang
    // bermassa cukup besar (>= 25% run utama) agar huruf 2-bagian tetap utuh.
    merged.sort((a, b) => b.$3.compareTo(a.$3));
    final primary = merged.first;
    var minX = primary.$1;
    var maxX = primary.$2;
    for (final other in merged.skip(1)) {
      if (other.$3 >= primary.$3 * 0.25) {
        if (other.$1 < minX) minX = other.$1;
        if (other.$2 > maxX) maxX = other.$2;
      }
    }
    return (minX, maxX);
  }

  static int _otsuThreshold(Int32List histogram, int totalPixels) {
    if (totalPixels <= 0) return 128;
    var sumAll = 0.0;
    for (var i = 0; i < 256; i++) {
      sumAll += i * histogram[i];
    }

    var sumB = 0.0;
    var wB = 0;
    var maxVariance = -1.0;
    var bestThreshold = 128;

    for (var t = 0; t < 256; t++) {
      wB += histogram[t];
      if (wB == 0) continue;
      final wF = totalPixels - wB;
      if (wF == 0) break;

      sumB += t * histogram[t];
      final mB = sumB / wB;
      final mF = (sumAll - sumB) / wF;
      final diff = mB - mF;
      final variance = wB.toDouble() * wF.toDouble() * diff * diff;
      if (variance > maxVariance) {
        maxVariance = variance;
        bestThreshold = t;
      }
    }
    return bestThreshold;
  }
}

class _PositionedChar {
  final String text;
  final double centerX;
  final double? confidence;

  const _PositionedChar({
    required this.text,
    required this.centerX,
    this.confidence,
  });
}
