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
        $rawRequestId = $context['request_id']
            ?? $request->header('X-Request-Id')
            ?? (string) Str::uuid();
        $safeRequestId = Str::limit((string) $rawRequestId, 100, '');
        if ($safeRequestId === '') {
            $safeRequestId = (string) Str::uuid();
        }

        AuditLog::create([
            'audit_id' => Str::limit((string) ($context['audit_id'] ?? (string) Str::uuid()), 100, ''),
            'user_id' => $user?->id,
            'who' => Str::limit((string) ($user?->email ?? 'unknown'), 100, ''),
            'what' => Str::limit($aksi, 100, ''),
            'event_time' => now(),
            'endpoint' => Str::limit((string) ($context['endpoint'] ?? $request->path()), 100, ''),
            'object_name' => Str::limit($objek, 100, ''),
            'result' => Str::limit($result, 50, ''),
            'db_user' => Str::limit((string) ($context['db_user'] ?? $this->databaseUser()), 100, ''),
            'request_id' => $safeRequestId,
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
