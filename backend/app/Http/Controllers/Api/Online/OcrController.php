<?php

namespace App\Http\Controllers\Api\Online;

use App\Http\Controllers\Controller;
use App\Services\GeminiOcrService;
use Illuminate\Http\Request;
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

        try {
            $text = $gemini->recognize($validated['image']);

            return response()->json([
                'status' => 'success',
                'text' => $text,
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
}