<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Api\Concerns\ResolvesPengaturanConflict;
use App\Http\Controllers\Controller;
use App\Models\Pengaturan;
use App\Services\AuditLogService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Throwable;

class PengaturanController extends Controller
{
    use ResolvesPengaturanConflict;

    /**
     * Menyimpan pengaturan pengguna yang terautentikasi.
     *
     * Konflik diselesaikan PER-FIELD: hanya field dengan timestamp lebih baru
     * yang menimpa nilai server. Identitas pengguna selalu dari token.
     */
    public function update(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'tema' => ['required', 'string', 'max:50'],
            'ukuran_teks' => ['required', 'integer', 'min:12', 'max:72'],
            'warna_kursor' => ['required', 'string', 'max:20'],
            'kontras' => ['required', 'string', 'max:20'],
            'otomatis_putar' => ['required', 'boolean'],
            'kecepatan_suara' => ['required', 'numeric', 'min:0.5', 'max:3'],
            'bahasa_suara' => ['required', 'string', 'max:20'],
            'mode_pembacaan' => 'required|string|in:offline,otomatis',
            'bahasa_aplikasi' => ['required', 'string', 'max:20'],
            'terakhir_diperbarui' => ['required', 'date', 'after:1970-01-01', 'before:2038-01-19'],
            'field_timestamps' => ['sometimes', 'array'],
            // Epoch 1970 adalah penanda aplikasi untuk field yang belum pernah diubah.
            'field_timestamps.*' => ['date', 'after_or_equal:1970-01-01', 'before:2038-01-19'],
        ]);

        $user = $request->user();

        try {
            $pengaturan = DB::transaction(function () use ($request, $validated, $user) {
                $server = Pengaturan::query()
                    ->where('user_id', $user->id)
                    ->lockForUpdate()
                    ->first();

                $pengaturan = $this->mergePengaturan(
                    $server,
                    $validated,
                    $user->id,
                );

                app(AuditLogService::class)->logActivity(
                    $request,
                    $user,
                    'UPDATE_PENGATURAN',
                    'PENGATURAN',
                    'SUCCESS',
                    ['endpoint' => $request->path()],
                );

                return $pengaturan;
            }, 3);
        } catch (Throwable $e) {
            report($e);

            return response()->json([
                'status' => 'error',
                'message' => 'Gagal menyimpan pengaturan',
            ], 500);
        }

        return response()->json([
            'status' => 'success',
            'pengaturan' => $this->pengaturanPayload($pengaturan),
        ], 200);
    }
}
