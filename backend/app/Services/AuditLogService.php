<?php

namespace App\Services;

use App\Models\AuditLog;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Str;

class AuditLogService
{
    /**
     * Catat aktivitas pengguna ke tabel audit_log.
     *
     * Skema audit_log saat ini memakai kolom who/what/event_time/object_name
     * setelah migrasi kolom lama (aktor, aksi, objek, timestamp) dihapus.
     *
     * @param  array{audit_id?: string, endpoint?: string, db_user?: string, request_id?: string}  $context
     */
    public function logActivity(
        Request $request,
        ?User $user,
        string $aksi,
        string $objek = 'users',
        string $result = 'SUCCESS',
        array $context = [],
    ): void {
        AuditLog::create([
            'audit_id' => $context['audit_id'] ?? (string) Str::uuid(),
            'user_id' => $user?->id,
            'who' => $user?->name ?? 'unknown',
            'what' => $aksi,
            'event_time' => now(),
            'endpoint' => $context['endpoint'] ?? $request->path(),
            'object_name' => $objek,
            'result' => $result,
            'db_user' => $context['db_user'] ?? $this->databaseUser(),
            'request_id' => $context['request_id']
                ?? $request->header('X-Request-Id')
                ?? (string) Str::uuid(),
        ]);
    }

    /**
     * Nama pengguna basis data aktif, dipakai sebagai jejak audit.
     */
    private function databaseUser(): string
    {
        $connection = config('database.default');

        return (string) (config("database.connections.{$connection}.username")
            ?? 'unknown');
    }
}
