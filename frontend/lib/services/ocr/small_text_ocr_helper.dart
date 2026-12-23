import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/services/ocr/ocr_engine.dart';

/// Jalur OCR kedua untuk teks kecil yang hilang pada pass pertama.
///
/// Detektor PP-OCR di plugin native membatasi sisi terpanjang input ke
/// 960 px dan tidak menyediakan opsi untuk menaikkannya. Pada foto besar
/// yang diperkecil ke 1280 px, baris teks kecil menjadi terlalu pendek
/// untuk terdeteksi. Jalur ini memotong wilayah teks dari citra sumber
/// beresolusi lebih tinggi menjadi tile-tile persegi yang tumpang tindih,
/// sehingga tiap tile masuk detektor tanpa diperkecil lagi dan teks kecil
/// tampil relatif lebih besar. Fragmen baris dari tile yang bersebelahan
/// digabung kembali menjadi baris utuh.
///
/// Jalur ini hanya berjalan bila hasil pass pertama sedikit, jadi dokumen
/// normal tidak membayar biaya inferensi tambahan.
class SmallTextOcrHelper {
  const SmallTextOcrHelper._();

  /// Hasil pass pertama sebanyak ini atau lebih sedikit dianggap "sedikit".
  static const int maxPass1LinesToAttempt = 6;

  /// Sisi tile persegi. Di bawah batas detektor native (960) agar tile
  /// tidak diperkecil lagi, tetapi cukup besar memuat beberapa baris.
  static const int tileSize = 640;

  /// Langkah antar tile; tumpang tindih 50% agar baris yang terpotong di
  /// satu tile tampil lebih utuh di tile tetangganya.
  static const int tileStep = 320;

  /// Batas jumlah tile per foto agar waktu inferensi tetap terkendali.
  /// Tile 640x640 hanya 0,41 megapiksel, jauh di bawah anggaran memori
  /// detektor (~150 MB per megapiksel input).
  static const int maxTiles = 12;

  /// Perluasan wilayah teks pass pertama ke segala arah, sebagai pecahan
  /// ukuran wilayahnya. Teks kecil biasanya mengelilingi teks besar yang
  /// sudah terbaca.
  static const double regionPaddingFraction = 0.35;

  /// Apakah jalur kedua layak dicoba untuk hasil pass pertama ini.
  ///
  /// [originalLongest] dan [recognizedLongest] adalah sisi terpanjang
  /// citra asli dan citra yang benar-benar dikenali pada pass pertama.
  /// Bila citra asli tidak lebih besar, tidak ada detail tambahan yang
  /// bisa digali dari tile.
  static bool shouldAttempt({
    required List<OcrLineData> pass1Lines,
    required double originalLongest,
    required double recognizedLongest,
  }) {
    if (pass1Lines.length > maxPass1LinesToAttempt) return false;
    if (recognizedLongest <= 0) return false;
    return originalLongest > recognizedLongest * 1.15;
  }

  /// Wilayah sumber yang akan di-tile, dalam koordinat citra sumber.
  ///
  /// [pass1Lines] berada dalam koordinat citra asli; [scaleToSource]
  /// mengubahnya ke koordinat citra sumber jalur kedua. Bila pass pertama
  /// kosong, seluruh citra menjadi wilayahnya.
  static Rect planRegion({
    required List<OcrLineData> pass1Lines,
    required Size sourceSize,
    required double scaleToSource,
  }) {
    final whole = Rect.fromLTWH(0, 0, sourceSize.width, sourceSize.height);
    if (pass1Lines.isEmpty) return whole;

    var bounds = _scaleRect(pass1Lines.first.boundingBox, scaleToSource);
    for (final line in pass1Lines.skip(1)) {
      bounds = bounds.expandToInclude(
        _scaleRect(line.boundingBox, scaleToSource),
      );
    }
    final padded = bounds.inflate(
      math.max(bounds.width, bounds.height) * regionPaddingFraction,
    );
    final region = padded.intersect(whole);
    return region.isEmpty ? whole : region;
  }

  /// Daftar tile persegi yang menutupi [region], dibatasi [maxTiles].
  ///
  /// Bila wilayah terlalu besar, langkah diperbesar (tumpang tindih
  /// berkurang) sampai jumlah tile muat, bukan wilayahnya yang dipotong.
  static List<Rect> planTiles(Rect region) {
    var step = tileStep.toDouble();
    var size = tileSize.toDouble();
    while (true) {
      final tiles = <Rect>[
        for (final top in _tileStarts(region.top, region.bottom, step, size))
          for (final left in _tileStarts(region.left, region.right, step, size))
            Rect.fromLTWH(left, top, size, size),
      ];
      if (tiles.length <= maxTiles) return tiles;
      if (step < size) {
        step = math.min(size, step * 1.5);
      } else if (size < 960) {
        // Wilayah sangat besar: tile diperbesar sampai batas detektor
        // native, bukan diberi celah yang tidak ter-OCR.
        size = math.min(960, size * 1.25);
        step = size;
      } else {
        return tiles.take(maxTiles).toList();
      }
    }
  }

  static List<double> _tileStarts(
    double start,
    double end,
    double step,
    double size,
  ) {
    final last = math.max(start, end - size);
    final starts = <double>[];
    var value = start;
    while (value < last) {
      starts.add(value);
      value += step;
    }
    starts.add(last);
    return starts;
  }

  /// Menggabungkan baris-baris dari semua tile menjadi baris utuh dalam
  /// koordinat citra sumber.
  ///
  /// [tileLines] adalah pasangan asal tile dan baris hasil OCR tile itu
  /// (koordinat lokal tile). Fragmen yang tumpang tindih secara vertikal
  /// dianggap satu baris; teksnya disambung dari kiri ke kanan dengan
  /// memangkas bagian yang sudah tercakup fragmen sebelumnya.
  static List<OcrLine> mergeTileLines(
    List<({Rect tile, List<OcrLine> lines})> tileLines,
  ) {
    final fragments = <OcrLine>[];
    for (final entry in tileLines) {
      for (final line in entry.lines) {
        if (line.text.trim().isEmpty || line.boundingBox.isEmpty) continue;
        fragments.add(
          OcrLine(
            text: line.text.trim(),
            boundingBox: line.boundingBox.shift(entry.tile.topLeft),
            angle: line.angle,
            confidence: line.confidence,
          ),
        );
      }
    }
    if (fragments.isEmpty) return const [];

    // Fragmen paling kiri diproses dulu agar baris terbentuk dari awal
    // barisnya; fragmen kanan kemudian memilih baris terdekat.
    fragments.sort((a, b) {
      final byLeft = a.boundingBox.left.compareTo(b.boundingBox.left);
      return byLeft != 0
          ? byLeft
          : a.boundingBox.top.compareTo(b.boundingBox.top);
    });

    final rows = <List<OcrLine>>[];
    for (final fragment in fragments) {
      // Baris dengan tepi atas terdekat, bukan baris pertama yang cocok:
      // baris-baris kecil yang rapat bisa sama-sama cocok.
      List<OcrLine>? bestRow;
      var bestDistance = double.infinity;
      for (final row in rows) {
        if (!_sameRow(row.first.boundingBox, fragment.boundingBox)) continue;
        final distance =
            (row.first.boundingBox.center.dy - fragment.boundingBox.center.dy)
                .abs();
        if (distance < bestDistance) {
          bestDistance = distance;
          bestRow = row;
        }
      }
      if (bestRow == null) {
        rows.add([fragment]);
      } else {
        bestRow.add(fragment);
      }
    }

    final merged = <OcrLine>[];
    for (final row in rows) {
      row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
      merged.add(_joinRow(row));
    }
    merged.sort((a, b) {
      final byTop = a.boundingBox.top.compareTo(b.boundingBox.top);
      return byTop != 0
          ? byTop
          : a.boundingBox.left.compareTo(b.boundingBox.left);
    });
    return merged;
  }

  static bool _sameRow(Rect a, Rect b) {
    // Kotak baris melengkung bisa sangat tinggi dan tumpang tindih
    // vertikal dengan baris tetangganya, jadi kedekatan tepi atas lebih
    // bisa diandalkan daripada tumpang tindih vertikal.
    final topDistance = (a.top - b.top).abs();
    return topDistance < 0.3 * math.min(a.height, b.height);
  }

  static OcrLine _joinRow(List<OcrLine> row) {
    var text = row.first.text;
    var bounds = row.first.boundingBox;
    var confidence = row.first.confidence;
    for (final fragment in row.skip(1)) {
      // Fragmen yang seluruhnya tercakup fragmen sebelumnya adalah
      // duplikat dari tile tetangga, bukan teks baru.
      if (fragment.boundingBox.right <= bounds.right + 1 &&
          text.contains(fragment.text)) {
        continue;
      }
      text = _joinFragmentText(text, bounds, fragment);
      bounds = bounds.expandToInclude(fragment.boundingBox);
      confidence = _minConfidence(confidence, fragment.confidence);
    }
    return OcrLine(text: text, boundingBox: bounds, confidence: confidence);
  }

  /// Menyambung [fragment] ke [text] yang sudah terkumpul sampai [bounds].
  static String _joinFragmentText(String text, Rect bounds, OcrLine fragment) {
    final fragmentText = fragment.text;
    // Tumpang tindih tekstual persis, misalnya "BATAM FABRICATION" +
    // "RICATION YARD" menjadi "BATAM FABRICATION YARD".
    final textualOverlap = _suffixPrefixOverlap(text, fragmentText);
    if (textualOverlap >= 3) {
      return text + fragmentText.substring(textualOverlap);
    }

    final overlapX = bounds.right - fragment.boundingBox.left;
    if (overlapX > 0) {
      // Kata pertama fragmen yang mirip kata terakhir teks terkumpul
      // adalah kata yang sama terbaca ulang dari tile tetangga, misalnya
      // "MILLION" + "HILLION WORKHO": buang kata pertamanya.
      final lastWord = text.split(' ').last;
      final firstSpace = fragmentText.indexOf(' ');
      if (firstSpace > 0) {
        final firstWord = fragmentText.substring(0, firstSpace);
        if (_commonSuffixLength(lastWord, firstWord) >=
            math.min(lastWord.length, firstWord.length) - 1) {
          final rest = fragmentText.substring(firstSpace + 1);
          return _needsSpace(text, rest) ? '$text $rest' : text + rest;
        }
      }
      // Perkirakan berapa karakter fragmen yang sudah tercakup dari
      // lebar rata-rata karakternya, lalu pangkas sebanyak itu.
      final charWidth = fragment.boundingBox.width / fragmentText.length;
      final covered = (overlapX / charWidth).round().clamp(
        0,
        fragmentText.length,
      );
      final rest = fragmentText.substring(covered).trimLeft();
      if (rest.isEmpty) return text;
      return _needsSpace(text, rest) ? '$text $rest' : text + rest;
    }

    // Celah sangat kecil berarti kata yang sama terpotong tile, misalnya
    // "MARJAN PAC" + "KAGE" menjadi "MARJAN PACKAGE" tanpa spasi.
    final gap = fragment.boundingBox.left - bounds.right;
    final charWidth = bounds.width / math.max(1, text.length);
    if (gap < charWidth * 0.3) return text + fragmentText;
    return '$text $fragmentText';
  }

  static bool _needsSpace(String text, String rest) =>
      !text.endsWith(' ') && !rest.startsWith(' ');

  static int _commonSuffixLength(String a, String b) {
    var length = 0;
    while (length < math.min(a.length, b.length) &&
        a[a.length - 1 - length] == b[b.length - 1 - length]) {
      length++;
    }
    return length;
  }

  static int _suffixPrefixOverlap(String a, String b) {
    final maxOverlap = math.min(a.length, b.length);
    for (var length = maxOverlap; length > 0; length--) {
      if (a.substring(a.length - length) == b.substring(0, length)) {
        return length;
      }
    }
    return 0;
  }

  static double? _minConfidence(double? a, double? b) {
    if (a == null) return b;
    if (b == null) return a;
    return math.min(a, b);
  }

  /// Apakah hasil jalur kedua cukup lebih kaya untuk menggantikan
  /// pass pertama. Ambang 40% karakter alfanumerik tambahan menjaga
  /// dokumen yang memang sedikit teksnya dari regresi.
  static bool isRicher({
    required List<OcrLine> recoveredLines,
    required List<OcrLineData> pass1Lines,
  }) {
    if (recoveredLines.isEmpty) return false;
    final recoveredChars = _alphanumericCount(
      recoveredLines.map((l) => l.text),
    );
    final pass1Chars = _alphanumericCount(pass1Lines.map((l) => l.text));
    if (pass1Chars == 0) return recoveredChars > 0;
    return recoveredChars > pass1Chars * 1.4;
  }

  static int _alphanumericCount(Iterable<String> texts) => texts.fold(
    0,
    (sum, text) => sum + text.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').length,
  );

  static Rect _scaleRect(Rect rect, double scale) => Rect.fromLTRB(
    rect.left * scale,
    rect.top * scale,
    rect.right * scale,
    rect.bottom * scale,
  );

  /// Memotong satu tile dari citra sumber menjadi PNG untuk mesin OCR.
  ///
  /// Tile yang melewati tepi citra diisi latar putih agar ukurannya tetap
  /// persegi dan detektor tidak melihat tepi potongan yang tajam.
  static Future<Uint8List?> cropTilePng(ui.Image source, Rect tile) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, tile.width, tile.height),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    canvas.drawImageRect(
      source,
      tile,
      Rect.fromLTWH(0, 0, tile.width, tile.height),
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
    final picture = recorder.endRecording();
    ui.Image? rendered;
    try {
      rendered = await picture.toImage(tile.width.round(), tile.height.round());
      final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return null;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      rendered?.dispose();
      picture.dispose();
    }
  }
}
