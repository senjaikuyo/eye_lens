<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AuditLog;
use App\Models\Masukan;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;
use Throwable;

class MasukanController extends Controller
{
    /**
     * Mengambil daftar masukan pengguna beserta statistik untuk admin (SKPL-F018).
     */
    public function index(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'search' => ['nullable', 'string', 'max:255'],
            'period' => ['nullable', 'in:all,today,week'],
            'per_page' => ['nullable', 'integer', 'min:1', 'max:100'],
        ]);

        $search = isset($validated['search']) ? trim($validated['search']) : '';
        $period = $validated['period'] ?? 'all';
        $perPage = $validated['per_page'] ?? 10;

        $now = now();
        $stats = [
            'total' => Masukan::query()->count(),
            'today' => Masukan::query()->whereDate('created_at', $now->toDateString())->count(),
            'this_week' => Masukan::query()
                ->whereBetween('created_at', [
                    $now->copy()->startOfWeek(),
                    $now->copy()->endOfWeek(),
                ])
                ->count(),
        ];

        $query = Masukan::query()
            ->with(['user:id,name,email'])
            ->latest();

        if ($period === 'today') {
            $query->whereDate('created_at', $now->toDateString());
        } elseif ($period === 'week') {
            $query->whereBetween('created_at', [
                $now->copy()->startOfWeek(),
                $now->copy()->endOfWeek(),
            ]);
        }

        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('pesan', 'like', '%' . $search . '%')
                    ->orWhereHas('user', function ($userQuery) use ($search) {
                        $userQuery->where('name', 'like', '%' . $search . '%')
                            ->orWhere('email', 'like', '%' . $search . '%');
                    });
            });
        }

        $masukans = $query->paginate($perPage)->appends($request->query());

        return response()->json([
            'status' => 'success',
            'stats' => $stats,
            'data' => $masukans->getCollection()->map(function (Masukan $item) {
                return [
                    'id' => $item->id,
                    'pesan' => $item->pesan,
                    'created_at' => $item->created_at?->toIso8601String(),
                    'created_at_human' => $item->created_at?->diffForHumans(),
                    'user' => $item->user ? [
                        'id' => $item->user->id,
                        'name' => $item->user->name,
                        'email' => $item->user->email,
                    ] : null,
                ];
            })->values(),
            'meta' => [
                'current_page' => $masukans->currentPage(),
                'per_page' => $masukans->perPage(),
                'total' => $masukans->total(),
                'last_page' => $masukans->lastPage(),
            ],
        ], 200);
    }

    /**
     * Menyimpan masukan/feedback pengguna yang terautentikasi (SKPL-F010).
     */
    public function store(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'pesan' => ['required', 'string', 'max:5000'],
        ]);

        $pesan = trim($validated['pesan']);
        if ($pesan === '') {
            throw ValidationException::withMessages([
                'pesan' => 'Pesan masukan tidak boleh kosong.',
            ]);
        }

        $user = $request->user();

        try {
            $masukan = DB::transaction(function () use ($user, $pesan) {
                $masukan = Masukan::query()->create([
                    'user_id' => $user->id,
                    'pesan' => $pesan,
                ]);

                AuditLog::create([
                    'user_id' => $user->id,
                    'aktor' => $user->name,
                    'aksi' => 'KIRIM_MASUKAN',
                    'objek' => 'MASUKAN',
                    'ip' => request()->ip(),
                    'result' => 'SUCCESS',
                    'user_agent' => request()->userAgent(),
                    'keterangan' => 'Masukan dikirim via API',
                    'timestamp' => now(),
                ]);

                return $masukan;
            }, 3);
        } catch (Throwable $e) {
            report($e);

            return response()->json([
                'status' => 'error',
                'message' => 'Gagal menyimpan masukan',
            ], 500);
        }

        return response()->json([
            'status' => 'success',
            'message' => 'Masukan berhasil dikirim',
            'masukan' => [
                'id' => $masukan->id,
                'pesan' => $masukan->pesan,
                'created_at' => $masukan->created_at?->toIso8601String(),
            ],
        ], 201);
    }
}