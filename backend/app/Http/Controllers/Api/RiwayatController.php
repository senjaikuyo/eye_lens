<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Riwayat;
use App\Services\AuditLogService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Riwayat teks milik pengguna yang login. Foto tidak disimpan di server. */
class RiwayatController extends Controller
{
    /** Sama dengan jumlah riwayat tersinkron yang disimpan aplikasi. */
    private const LIMIT = 50;

    public function index(Request $request): JsonResponse
    {
        $riwayat = Riwayat::query()
            ->where('user_id', $request->user()->id)
            ->whereNotNull('client_uuid')
            ->orderByDesc('waktu')
            ->orderByDesc('id')
            ->limit(self::LIMIT)
            ->get()
            ->map(fn (Riwayat $item) => [
                'client_uuid' => $item->client_uuid,
                'judul' => $item->judul,
                'isi_teks' => $item->isi_teks,
                'jumlah_kata' => $item->jumlah_kata,
                'sumber' => $item->sumber,
                'waktu' => $item->waktu->toIso8601ZuluString(),
            ]);

        return response()->json(['status' => 'success', 'riwayat' => $riwayat]);
    }

    public function destroy(Request $request, string $clientUuid): JsonResponse
    {
        return $this->delete($request, $clientUuid);
    }

    public function destroyAll(Request $request): JsonResponse
    {
        return $this->delete($request, null);
    }

    /** Menghapus yang sudah tidak ada tetap dianggap berhasil. */
    private function delete(Request $request, ?string $clientUuid): JsonResponse
    {
        $user = $request->user();

        Riwayat::query()
            ->where('user_id', $user->id)
            ->when($clientUuid !== null, fn ($query) => $query->where('client_uuid', $clientUuid))
            ->delete();

        app(AuditLogService::class)->logActivity(
            $request,
            $user,
            'HAPUS_RIWAYAT',
            'RIWAYAT',
            'SUCCESS',
            ['endpoint' => $request->path()],
        );

        return response()->json(['status' => 'success']);
    }
}
