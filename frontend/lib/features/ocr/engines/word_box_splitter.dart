import 'dart:ui';

import 'package:eye_lens/features/ocr/engines/ocr_engine.dart';

/// Strategi memecah satu box baris menjadi box per kata.
///
/// Mesin OCR tertentu hanya mengembalikan batas baris. EyeLens butuh batas
/// per kata untuk memilih kata di dalam bingkai potongan dan untuk menghitung
/// baseline orientasi, sehingga batas baris perlu dipecah kembali.
abstract interface class WordBoxStrategy {
  /// Mengembalikan daftar kata dengan posisi di dalam [line].
  ///
  /// Mengembalikan daftar kosong bila baris tidak menghasilkan kata yang sah.
  List<OcrWord> split(OcrLine line);
}

/// Memecah baris menurut perkiraan lebar tiap karakter.
///
/// Setiap karakter diberi bobot lebar tipikal (huruf lebar, sempit, atau
/// sedang), lalu posisi batas kata dihitung dari bobot kumulatif. Hasilnya
/// perkiraan, bukan posisi piksel presisi, tetapi cukup untuk memilih kata
/// di dalam bingkai dan untuk menentukan arah baris.
class ProportionalWordBoxStrategy implements WordBoxStrategy {
  /// Bobot karakter yang umumnya lebih lebar dari rata-rata.
  static const Set<String> _wideCharacters = {
    'm', 'w', 'M', 'W', 'O', 'Q', 'G', '@', '%', '&',
  };

  /// Bobot karakter yang umumnya lebih sempit dari rata-rata.
  static const Set<String> _narrowCharacters = {
    'i', 'l', 'j', 't', 'f', 'r', 'I', '1', '!', '|', '.', ',', ':', ';', ' ',
  };

  static const double _wideWeight = 1.5;
  static const double _narrowWeight = 0.6;
  static const double _normalWeight = 1.0;

  const ProportionalWordBoxStrategy();

  /// Bobot lebar satu karakter pada skala relatif.
  static double weightOf(String character) {
    if (_wideCharacters.contains(character)) return _wideWeight;
    if (_narrowCharacters.contains(character)) return _narrowWeight;
    return _normalWeight;
  }

  @override
  List<OcrWord> split(OcrLine line) {
    // Jalur presisi: bila mesin memberi box per karakter, susun kata dari
    // batas karakter yang sebenarnya.
    final fromCharacters = _splitFromCharacters(line);
    if (fromCharacters != null) return fromCharacters;

    final words = line.text.split(RegExp(r'\s+'))
      ..removeWhere((word) => word.trim().isEmpty);
    if (words.isEmpty) return const [];
    if (words.length == 1) {
      return [
        OcrWord(
          text: words.single,
          boundingBox: line.boundingBox,
          confidence: line.confidence,
        ),
      ];
    }

    // Bobot tiap posisi karakter pada teks lengkap, termasuk pemisah spasi,
    // supaya lebar total sama dengan lebar baris yang diukur.
    final text = line.text;
    final weights = <double>[];
    for (final rune in text.runes) {
      weights.add(weightOf(String.fromCharCode(rune)));
    }
    final totalWeight = weights.fold<double>(0, (sum, w) => sum + w);
    if (totalWeight <= 0) {
      return [
        OcrWord(
          text: words.join(' '),
          boundingBox: line.boundingBox,
          confidence: line.confidence,
        ),
      ];
    }

    // Petakan setiap kata ke rentang karakter agar batasnya jatuh tepat di
    // spasi, bukan di tengah kata.
    final spans = <_WordSpan>[];
    int cursor = 0;
    for (final word in words) {
      final start = text.indexOf(word, cursor);
      if (start < 0) return const [];
      final end = start + word.length;
      spans.add(_WordSpan(start: start, end: end));
      cursor = end;
    }

    final box = line.boundingBox;
    final splitWords = <OcrWord>[];
    for (final span in spans) {
      final beforeWeight = weights
          .take(span.start)
          .fold<double>(0, (sum, w) => sum + w);
      final spanWeight = weights
          .getRange(span.start, span.end)
          .fold<double>(0, (sum, w) => sum + w);

      final left = box.left + (beforeWeight / totalWeight) * box.width;
      final right = left + (spanWeight / totalWeight) * box.width;
      splitWords.add(
        OcrWord(
          text: text.substring(span.start, span.end),
          boundingBox: Rect.fromLTRB(left, box.top, right, box.bottom),
          confidence: line.confidence,
        ),
      );
    }
    return splitWords;
  }

  /// Menyusun kata dari batas karakter asli bila informasinya lengkap.
  ///
  /// Mengembalikan null bila mesin tidak memberi karakter, atau bila jumlah
  /// karakter tidak sepadan dengan teks baris (mis. spasi tidak dilaporkan),
  /// sehingga pemanggil jatuh ke perkiraan berbobot.
  List<OcrWord>? _splitFromCharacters(OcrLine line) {
    final characters = line.characters;
    if (characters.isEmpty) return null;

    final text = line.text;
    final compactText = text.replaceAll(RegExp(r'\s+'), '');
    final compactCharacters = characters
        .where((c) => c.text.trim().isNotEmpty)
        .toList(growable: false);
    if (compactCharacters.isEmpty) return null;
    if (compactCharacters.length != compactText.length) return null;

    // Petakan karakter ke posisinya di teks asli, lewati spasi.
    final positionToCharacter = <int, int>{};
    var characterCursor = 0;
    for (var i = 0; i < text.length; i++) {
      if (text[i].trim().isEmpty) continue;
      positionToCharacter[i] = characterCursor++;
    }
    if (positionToCharacter.length != compactCharacters.length) return null;

    final wordRanges = <_WordRange>[];
    var currentStart = -1;
    for (var i = 0; i < text.length; i++) {
      final isSpace = text[i].trim().isEmpty;
      if (isSpace) {
        if (currentStart >= 0) {
          wordRanges.add(_WordRange(currentStart, i));
          currentStart = -1;
        }
      } else if (currentStart < 0) {
        currentStart = i;
      }
    }
    if (currentStart >= 0) wordRanges.add(_WordRange(currentStart, text.length));
    if (wordRanges.isEmpty) return null;

    final words = <OcrWord>[];
    for (final range in wordRanges) {
      Rect? bounds;
      double confidenceSum = 0;
      int confidenceCount = 0;
      for (var i = range.start; i < range.end; i++) {
        final characterIndex = positionToCharacter[i];
        if (characterIndex == null) continue;
        final character = compactCharacters[characterIndex];
        bounds = bounds == null
            ? character.boundingBox
            : bounds.expandToInclude(character.boundingBox);
        if (character.confidence != null) {
          confidenceSum += character.confidence!;
          confidenceCount++;
        }
      }
      if (bounds == null) continue;
      words.add(
        OcrWord(
          text: text.substring(range.start, range.end),
          boundingBox: bounds,
          confidence: confidenceCount > 0
              ? confidenceSum / confidenceCount
              : line.confidence,
        ),
      );
    }
    return words.isEmpty ? null : words;
  }
}

/// Rentang satu kata pada teks baris.
class _WordRange {
  final int start;
  final int end;

  const _WordRange(this.start, this.end);
}

/// Rentang karakter satu kata pada teks baris.
class _WordSpan {
  final int start;
  final int end;

  const _WordSpan({required this.start, required this.end});
}

/// Mengisi [OcrLine.elements] pada halaman yang belum punya batas per kata.
///
/// Mesin yang sudah menyediakan batas kata dilewati agar posisi aslinya tetap
/// dipakai.
OcrPage fillMissingWordBoxes(
  OcrPage page, {
  WordBoxStrategy strategy = const ProportionalWordBoxStrategy(),
}) {
  final blocks = <OcrBlock>[];
  for (final block in page.blocks) {
    final lines = <OcrLine>[];
    for (final line in block.lines) {
      if (line.elements.isNotEmpty) {
        lines.add(line);
        continue;
      }
      lines.add(
        OcrLine(
          text: line.text,
          boundingBox: line.boundingBox,
          angle: line.angle,
          confidence: line.confidence,
          elements: strategy.split(line),
          characters: line.characters,
        ),
      );
    }
    blocks.add(
      OcrBlock(text: block.text, boundingBox: block.boundingBox, lines: lines),
    );
  }
  return OcrPage(blocks: blocks);
}
