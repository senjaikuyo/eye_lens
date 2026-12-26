import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:eye_lens/services/auth/auth_service.dart';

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
           sessionProvider ??
           (authService ?? AuthService()).getSession;

  Future<String> recognizeImage(List<int> imageBytes) async {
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

    return (data['text'] as String).trim();
  }
}
