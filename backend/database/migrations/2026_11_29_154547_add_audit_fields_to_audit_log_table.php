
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
        Schema::table('audit_log', function (Blueprint $table) {
            $table->string('audit_id', 50)->nullable()->unique();
            $table->string('who', 100)->nullable();
            $table->string('what', 100)->nullable();
            $table->dateTimeTz('event_time')->nullable();
            $table->string('endpoint', 255)->nullable();
            $table->string('object_name', 255)->nullable();
            $table->string('db_user', 100)->nullable();
            $table->string('request_id', 100)->nullable();
        });

        // Isi kolom baru dari data audit lama.
        DB::table('audit_log')
            ->orderBy('id')
            ->chunkById(100, function ($logs) {
                foreach ($logs as $log) {
                    DB::table('audit_log')
                        ->where('id', $log->id)
                        ->update([
                            'audit_id' => (string) Str::uuid(),
                            'who' => $log->aktor
                                ?? ($log->user_id
                                    ? 'user_' . $log->user_id
                                    : 'unknown'),
                            'what' => $log->aksi,
                            'event_time' => $log->timestamp,
                            'object_name' => $log->objek,
                        ]);
                }
            });
    }

    public function down(): void
    {
        Schema::table('audit_log', function (Blueprint $table) {
            $table->dropUnique(['audit_id']);

            $table->dropColumn([
                'audit_id',
                'who',
                'what',
                'event_time',
                'endpoint',
                'object_name',
                'db_user',
                'request_id',
            ]);
        });
    }
};
