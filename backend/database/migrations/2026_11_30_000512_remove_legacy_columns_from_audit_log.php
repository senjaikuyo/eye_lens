
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('audit_log', function (Blueprint $table) {
            // Hapus foreign key dan kolom user_id.
            $table->dropForeign(['user_id']);

            // Hapus seluruh atribut lama.
            $table->dropColumn([
                'user_id',
                'aktor',
                'aksi',
                'objek',
                'ip',
                'user_agent',
                'keterangan',
                'timestamp',
            ]);
        });
    }

    public function down(): void
    {
        Schema::table('audit_log', function (Blueprint $table) {
            $table->foreignId('user_id')
                ->nullable()
                ->constrained('users')
                ->nullOnDelete();

            $table->string('aktor')->nullable();
            $table->string('aksi', 50);
            $table->string('objek', 100);
            $table->string('ip', 45)->nullable();
            $table->text('user_agent')->nullable();
            $table->text('keterangan')->nullable();
            $table->timestamp('timestamp')->useCurrent();
        });
    }
};
