
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

return new class extends Migration
{
    public function up(): void
    {
        $dbUser = DB::connection()->getConfig('username') ?? 'unknown';

        // Lengkapi data lama sebelum kolom menjadi NOT NULL.
        DB::table('audit_log')
            ->orderBy('id')
            ->chunkById(100, function ($logs) use ($dbUser) {
                foreach ($logs as $log) {
                    DB::table('audit_log')
                        ->where('id', $log->id)
                        ->update([
                            'audit_id' => $log->audit_id ?: (string) Str::uuid(),

                            'who' => $log->who
                                ?: ($log->aktor
                                    ?: ($log->user_id
                                        ? 'user_' . $log->user_id
                                        : 'unknown')),

                            'what' => $log->what
                                ?: ($log->aksi ?: 'UNKNOWN'),

                            'event_time' => $log->event_time
                                ?? $log->timestamp
                                ?? now(),

                            'endpoint' => $log->endpoint ?: 'UNKNOWN',

                            'object_name' => $log->object_name
                                ?: ($log->objek ?: 'UNKNOWN'),

                            'db_user' => $log->db_user ?: $dbUser,

                            'request_id' => $log->request_id
                                ?: (string) Str::uuid(),
                        ]);
                }
            });

        // Ubah seluruh kolom baru menjadi NOT NULL.
        Schema::table('audit_log', function (Blueprint $table) {
            $table->string('audit_id', 50)->nullable(false)->change();
            $table->string('who', 100)->nullable(false)->change();
            $table->string('what', 100)->nullable(false)->change();
            $table->dateTime('event_time')->nullable(false)->change();
            $table->string('endpoint', 255)->nullable(false)->change();
            $table->string('object_name', 255)->nullable(false)->change();
            $table->string('db_user', 100)->nullable(false)->change();
            $table->string('request_id', 100)->nullable(false)->change();
        });
    }

    public function down(): void
    {
        Schema::table('audit_log', function (Blueprint $table) {
            $table->string('audit_id', 50)->nullable()->change();
            $table->string('who', 100)->nullable()->change();
            $table->string('what', 100)->nullable()->change();
            $table->dateTime('event_time')->nullable()->change();
            $table->string('endpoint', 255)->nullable()->change();
            $table->string('object_name', 255)->nullable()->change();
            $table->string('db_user', 100)->nullable()->change();
            $table->string('request_id', 100)->nullable()->change();
        });
    }
};
