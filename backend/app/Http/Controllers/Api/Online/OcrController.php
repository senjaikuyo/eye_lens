<?php

namespace App\Http\Controllers\Api\Online;

use App\Http\Controllers\Controller;
use App\Services\GeminiOcrService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Log;
use Throwable;

class OcrController extends Controller
{
    public function recognize(
        Request $request,
        GeminiOcrService $gemini
    ) {
        $validated = $request->validate([
            'image' => [
                'required',
                'image',
                'mimes:jpg,jpeg,png,webp',
                'max:5120',
            ],
        ]);

        if (! $this->consumeDailyQuota()) {
            return response()->json([
                'status' => 'error',
                'message' => 'Kuota OCR online hari ini habis.',
            ], 429);
        }

        try {
            $result = $gemini->recognize($validated['image']);

            return response()->json([
                'status' => 'success',
                'text' => $result['text'],
                'lines' => $result['lines'],
            ], 200);
        } catch (Throwable $e) {
            Log::error('Gemini OCR gagal', [
                'type' => get_class($e),
                'message' => $e->getMessage(),
            ]);

            return response()->json([
                'status' => 'error',
                'message' => 'OCR online gagal diproses.',
            ], 502);
        }
    }

    /** Batas harian backend agar kuota gratis Gemini tidak terlampaui. */
    private function consumeDailyQuota(): bool
    {
        $limit = (int) config('services.gemini.daily_limit', 450);
        $key = 'gemini-ocr:'.now()->toDateString();

        Cache::add($key, 0, now()->endOfDay());

        return Cache::increment($key) <= $limit;
    }
}
