<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Perbesar kapasitas riwayat.judul agar menampung ciphertext AES-256-GCM
     * berversi "v1:" (base64 nonce+tag+payload) untuk judul hingga 255 karakter.
     *
     * Perubahan VARCHAR(255) -> TEXT hanya memperlebar kolom; seluruh data
     * judul yang sudah ada (plaintext maupun ciphertext isi_teks) tetap utuh.
     */
    public function up(): void
    {
        Schema::table('riwayat', function (Blueprint $table) {
            $table->text('judul')->change();
        });
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::table('riwayat', function (Blueprint $table) {
            $table->string('judul')->change();
        });
    }
};
