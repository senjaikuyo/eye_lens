<?php

namespace App\Services;

use Illuminate\Http\Client\RequestException;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Http;
use RuntimeException;
use Throwable;

class GeminiOcrService
{
    /** Jeda (ms) sebelum tiap coba-ulang saat Gemini menjawab 503. */
    private const RETRY_DELAYS = [1000, 2000];

    /**
     * Lewat dari ini tidak dicoba lagi: aplikasi hanya menunggu 20 detik,
     * lalu membaca offline.
     */
    private const RETRY_BUDGET_SECONDS = 8;

    /**
     * @return array{text: string, lines: array<int, array{text: string, box: array<int, int>|null}>}
     */
    public function recognize(UploadedFile $image): array
    {
        $apiKey = config('services.gemini.api_key');
        $model = config('services.gemini.model');

        if (! $apiKey || ! $model) {
            throw new RuntimeException(
                'Konfigurasi Gemini belum tersedia.'
            );
        }

        $base64 = base64_encode(
            file_get_contents($image->getRealPath())
        );

        $startedAt = now();

        $response = Http::withHeaders([
            'x-goog-api-key' => $apiKey,
        ])
            ->timeout(60)
            ->retry(
                self::RETRY_DELAYS,
                when: fn (Throwable $e) => $e instanceof RequestException
                    && $e->response->status() === 503
                    && $startedAt->diffInSeconds(now()) < self::RETRY_BUDGET_SECONDS,
                throw: false,
            )
            ->post(
                "https://generativelanguage.googleapis.com/v1beta/models/{$model}:generateContent",
                [
                    'contents' => [
                        [
                            'parts' => [
                                [
                                    'text' => 'Transkrip persis semua teks yang terlihat pada gambar ini, satu entri per baris teks, urut sesuai urutan baca dari atas ke bawah. Untuk tiap baris, sertakan box_2d yaitu kotak pembatas baris tersebut dalam koordinat [ymin, xmin, ymax, xmax] ternormalisasi 0-1000. Tulis hanya teks yang benar-benar terlihat, kata demi kata. Jangan menebak, jangan melengkapi, jangan mengoreksi ejaan, jangan menambahkan penjelasan, dan jangan membuang baris apa pun, termasuk baris di tengah dan bawah gambar; setiap baris teks yang terlihat wajib jadi satu entri.',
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
                        'responseMimeType' => 'application/json',
                        'responseSchema' => [
                            'type' => 'ARRAY',
                            'items' => [
                                'type' => 'OBJECT',
                                'properties' => [
                                    'text' => ['type' => 'STRING'],
                                    'box_2d' => [
                                        'type' => 'ARRAY',
                                        'items' => ['type' => 'INTEGER'],
                                    ],
                                ],
                                'required' => ['text', 'box_2d'],
                                'propertyOrdering' => ['text', 'box_2d'],
                            ],
                        ],
                    ],
                ]
            );

        if (! $response->successful()) {
            throw new RuntimeException(
                'Gemini API gagal: '.$response->status()
            );
        }

        $raw = $response->json(
            'candidates.0.content.parts.0.text'
        );

        if (! is_string($raw) || trim($raw) === '') {
            throw new RuntimeException(
                'Gemini tidak menghasilkan teks OCR.'
            );
        }

        $result = self::parseResult($raw);

        if (trim($result['text']) === '') {
            throw new RuntimeException(
                'Gemini tidak menghasilkan teks OCR.'
            );
        }

        return $result;
    }

    /**
     * Mengurai keluaran Gemini menjadi teks + baris berkoordinat.
     *
     * Kotak yang tidak valid tidak membuang barisnya: teks dipertahankan
     * apa adanya (tanpa saring teks), kotaknya saja yang dikosongkan.
     * JSON yang rusak diperlakukan sebagai teks polos seperti perilaku lama.
     *
     * @return array{text: string, lines: array<int, array{text: string, box: array<int, int>|null}>}
     */
    public static function parseResult(string $raw): array
    {
        $decoded = json_decode(trim($raw), true);

        if (! is_array($decoded)) {
            $text = trim($raw);

            return [
                'text' => $text,
                'lines' => array_map(
                    fn (string $line) => ['text' => $line, 'box' => null],
                    explode("\n", $text)
                ),
            ];
        }

        $lines = [];

        foreach ($decoded as $entry) {
            if (! is_array($entry)) {
                continue;
            }

            $text = $entry['text'] ?? $entry['label'] ?? null;

            if (! is_string($text)) {
                continue;
            }

            $lines[] = [
                'text' => $text,
                'box' => self::validBox($entry['box_2d'] ?? $entry['box'] ?? null),
            ];
        }

        return [
            'text' => implode("\n", array_column($lines, 'text')),
            'lines' => $lines,
        ];
    }

    /**
     * @return array<int, int>|null [ymin, xmin, ymax, xmax] ternormalisasi 0-1000
     */
    private static function validBox(mixed $box): ?array
    {
        if (! is_array($box) || count($box) !== 4) {
            return null;
        }

        $values = [];

        foreach ($box as $value) {
            if (! is_numeric($value)) {
                return null;
            }

            $values[] = (int) round((float) $value);
        }

        [$ymin, $xmin, $ymax, $xmax] = $values;

        if ($ymin < 0 || $xmin < 0 || $ymax > 1000 || $xmax > 1000) {
            return null;
        }

        if ($ymin >= $ymax || $xmin >= $xmax) {
            return null;
        }

        return $values;
    }
}
