import 'dart:ui';

/// Kontrak mesin OCR yang netral terhadap penyedia.
///
/// Semua kode di hilir (formatter, urutan baca, overlay, pemilihan kata)
/// bekerja pada DTO internal EyeLens, bukan pada tipe pustaka OCR tertentu.
/// Dengan satu kontrak ini, mesin dapat diganti tanpa menyentuh fitur lain.
abstract interface class OcrEngine {
  /// Membaca teks dari citra pada [tempFilePath].
  ///
  /// Pemanggil bertanggung jawab menyiapkan file sementara dan menghapusnya.
  /// Koordinat pada hasil berada pada ruang citra yang diserahkan, dengan
  /// origin di kiri atas.
  Future<OcrPage> recognize(String tempFilePath);

  /// Membebaskan sumber daya native milik mesin.
  Future<void> dispose();
}

/// Kemampuan opsional mesin OCR untuk melaporkan wilayah deteksi teks mentah
/// sebelum penyaringan confidence recognizer.
///
/// Dipakai sebagai sinyal untuk mendeteksi kotak vertikal tinggi (seperti
/// teks bertumpuk `D/O/R/O/N/G`) yang gagal dikenali pada pass standar.
abstract interface class TextRegionOcrEngine {
  Future<List<Rect>> detectRegions(String tempFilePath);
}

/// Satu halaman hasil OCR.
class OcrPage {
  final List<OcrBlock> blocks;

  const OcrPage({required this.blocks});

  static const OcrPage empty = OcrPage(blocks: []);
}

/// Kelompok baris yang berdekatan, setara paragraf atau kolom.
class OcrBlock {
  final String text;
  final Rect boundingBox;
  final List<OcrLine> lines;

  const OcrBlock({
    required this.text,
    required this.boundingBox,
    required this.lines,
  });
}

/// Satu baris teks beserta posisinya.
class OcrLine {
  final String text;
  final Rect boundingBox;

  /// Sudut kemiringan baris dalam derajat, searah jarum jam.
  ///
  /// Null bila mesin tidak menyediakannya; konsumen akan memperkirakannya
  /// dari geometri kata seperti sebelumnya.
  final double? angle;

  /// Keyakinan pengenalan 0..1, bila mesin menyediakannya.
  final double? confidence;

  final List<OcrWord> elements;

  /// Batas per karakter bila mesin menyediakannya.
  ///
  /// Dipakai untuk menyusun kata secara presisi. Mesin yang tidak
  /// menyediakannya membiarkan daftar ini kosong dan kata disusun dari
  /// perkiraan lebar karakter.
  final List<OcrCharacter> characters;

  const OcrLine({
    required this.text,
    required this.boundingBox,
    this.angle,
    this.confidence,
    this.elements = const [],
    this.characters = const [],
  });
}

/// Satu karakter di dalam baris beserta posisinya.
class OcrCharacter {
  final String text;
  final Rect boundingBox;
  final double? confidence;

  const OcrCharacter({
    required this.text,
    required this.boundingBox,
    this.confidence,
  });
}

/// Satu kata di dalam baris.
///
/// Mesin yang hanya mengembalikan batas baris tetap mengisi daftar ini lewat
/// pemecah box kata, sehingga fitur pemilihan kata tetap berfungsi.
class OcrWord {
  final String text;
  final Rect boundingBox;
  final double? confidence;

  const OcrWord({
    required this.text,
    required this.boundingBox,
    this.confidence,
  });
}
