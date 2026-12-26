import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:eye_lens/services/auth/auth_service.dart';

/// Satu baris hasil OCR online beserta kotak posisinya bila tersedia.
///
/// [box] adalah [ymin, xmin, ymax, xmax] ternormalisasi 0-1000 dari
/// backend; null bila backend tidak memberi kotak yang valid.
class GeminiOcrLine {
  final String text;
  final List<int>? box;

  const GeminiOcrLine({required this.text, this.box});
}

/// Hasil OCR online: teks lengkap dan baris-baris berkoordinat.
class GeminiOcrResult {
  final String text;
  final List<GeminiOcrLine> lines;

  const GeminiOcrResult({required this.text, this.lines = const []});
}

class GeminiOcrApiService {
  final http.Client _client;

  final Future<String> Function() _baseUrlProvider;
  final Future<AuthSession?> Function() _sessionProvider;

  GeminiOcrApiService({
    AuthService? authService,
    http.Client? client,
    Future<String> Function()? baseUrlProvider,
    Future<AuthSession?> Function()? sessionProvider,
  }) : _client = client ?? http.Client(),
       _baseUrlProvider = baseUrlProvider ?? AuthService.getBaseUrl,
       _sessionProvider =
           sessionProvider ?? (authService ?? AuthService()).getSession;

  Future<GeminiOcrResult> recognizeImage(List<int> imageBytes) async {
    final session = await _sessionProvider();
    final token = session?.token;

    if (token == null || token.isEmpty) {
      throw Exception('Sesi pengguna tidak valid.');
    }

    final baseUrl = await _baseUrlProvider();

    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/ocr/online'),
    );

    request.headers.addAll({
      'Accept': 'application/json',
      'Authorization': 'Bearer $token',
    });

    request.files.add(
      http.MultipartFile.fromBytes(
        'image',
        imageBytes,
        filename: 'ocr_image.jpg',
      ),
    );

    final streamedResponse = await _client
        .send(request)
        .timeout(const Duration(seconds: 75));

    final response = await http.Response.fromStream(streamedResponse);

    dynamic data;

    try {
      data = jsonDecode(response.body);
    } on FormatException {
      throw Exception('Respons server bukan JSON yang valid.');
    }

    if (response.statusCode != 200) {
      throw Exception(
        data is Map
            ? data['message'] ?? 'OCR online gagal.'
            : 'OCR online gagal.',
      );
    }

    if (data is! Map<String, dynamic> ||
        data['status'] != 'success' ||
        data['text'] is! String) {
      throw Exception('Respons OCR online tidak valid.');
    }

    return GeminiOcrResult(
      text: (data['text'] as String).trim(),
      lines: _parseLines(data['lines']),
    );
  }

  /// Mengurai `lines` dari backend; respons lama tanpa `lines`
  /// menghasilkan daftar kosong dan pemanggil memakai teks polos.
  static List<GeminiOcrLine> _parseLines(dynamic rawLines) {
    if (rawLines is! List) return const [];

    final lines = <GeminiOcrLine>[];
    for (final entry in rawLines) {
      if (entry is! Map || entry['text'] is! String) continue;
      lines.add(
        GeminiOcrLine(
          text: entry['text'] as String,
          box: _parseBox(entry['box']),
        ),
      );
    }
    return lines;
  }

  static List<int>? _parseBox(dynamic rawBox) {
    if (rawBox is! List || rawBox.length != 4) return null;

    final values = <int>[];
    for (final value in rawBox) {
      if (value is! num) return null;
      values.add(value.round());
    }

    final [ymin, xmin, ymax, xmax] = values;
    if (ymin < 0 || xmin < 0 || ymax > 1000 || xmax > 1000) return null;
    if (ymin >= ymax || xmin >= xmax) return null;
    return values;
  }
}
