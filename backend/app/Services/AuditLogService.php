<?php

namespace App\Services;

use App\Models\AuditLog;
use App\Models\User;
use Illuminate\Http\Request;

class AuditLogService
{
    /**
     * Catat aktivitas pengguna ke tabel audit_log.
     */
    public function logActivity(
        Request $request,
        ?User $user,
        string $aksi,
        string $objek = 'users',
        string $result = 'SUCCESS',
    ): void {
        AuditLog::create([
            'user_id' => $user?->id,
            'aktor' => $user?->name,
            'aksi' => $aksi,
            'objek' => $objek,
            'ip' => $request->ip(),
            'result' => $result,
            'user_agent' => $request->userAgent(),
            'timestamp' => now(),
        ]);
    }
}
