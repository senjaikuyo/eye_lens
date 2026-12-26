<?php

namespace App\Services;

use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use RuntimeException;

class GeminiOcrService
{
    public function recognize(UploadedFile $image): string
    {
        $apiKey = config('services.gemini.api_key');
        $model = config('services.gemini.model');

        if (!$apiKey || !$model) {
            throw new RuntimeException(
                'Konfigurasi Gemini belum tersedia.'
            );
        }

        $base64 = base64_encode(
            file_get_contents($image->getRealPath())
        );

        $response = Http::withHeaders([
            'x-goog-api-key' => $apiKey,
        ])
            ->timeout(60)
            ->post(
                "https://generativelanguage.googleapis.com/v1beta/models/{$model}:generateContent",
                [
                    'contents' => [
                        [
                            'parts' => [
                                [
                                    'text' => 'Transkripsikan seluruh teks yang terlihat pada gambar persis apa adanya, kata demi kata. Jangan menebak, jangan menambahkan penjelasan, ringkasan, koreksi, atau informasi yang tidak terlihat. Pertahankan urutan pembacaan dan baris teks.'
                                ],
                                [
                                    'inline_data' => [
                                        'mime_type' => $image->getMimeType(),
                                        'data' => $base64,
                                    ],
                                ],
                            ],
                        ],
                    ],
                    'generationConfig' => [
                        'temperature' => 0,
                    ],
                ]
            );

        if (!$response->successful()) {
            throw new RuntimeException(
                'Gemini API gagal: ' . $response->status()
            );
        }

        $text = $response->json(
            'candidates.0.content.parts.0.text'
        );

        if (!is_string($text) || trim($text) === '') {
            throw new RuntimeException(
                'Gemini tidak menghasilkan teks OCR.'
            );
        }

        return trim($text);
    }
}
