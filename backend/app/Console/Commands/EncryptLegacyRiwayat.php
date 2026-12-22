<?php

namespace App\Console\Commands;

use App\Models\Casts\EncryptedOcrText;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Throwable;

class EncryptLegacyRiwayat extends Command
{
    protected $signature = 'riwayat:encrypt-legacy {--dry-run : Hitung baris plaintext tanpa mengubah data}';

    protected $description = 'Migrasi riwayat.judul dan riwayat.isi_teks plaintext lama menjadi ciphertext AES-256-GCM (idempoten, aman diulang)';

    public function handle(): int
    {
        $cipher = new EncryptedOcrText;
        $dryRun = (bool) $this->option('dry-run');
        $encrypted = 0;
        $skipped = 0;

        try {
            DB::table('riwayat')
                ->select(['id', 'judul', 'isi_teks'])
                ->orderBy('id')
                ->chunkById(100, function ($rows) use ($cipher, $dryRun, &$encrypted, &$skipped): void {
                    foreach ($rows as $row) {
                        $updates = [];

                        foreach (['judul', 'isi_teks'] as $column) {
                            $value = $row->{$column};

                            if ($value === null || $value === '' || $cipher->isEncrypted((string) $value)) {
                                continue;
                            }

                            // isi_teks lama bisa berupa ciphertext format
                            // Laravel 'encrypted'; dekripsi dulu agar yang
                            // dienkripsi GCM adalah plaintext aslinya.
                            $plaintext = $cipher->isLegacyLaravelEncrypted((string) $value)
                                ? $cipher->decryptLegacy((string) $value)
                                : (string) $value;

                            $updates[$column] = $cipher->encrypt($plaintext);
                        }

                        if ($updates === []) {
                            $skipped++;

                            continue;
                        }

                        if ($dryRun) {
                            $encrypted++;

                            continue;
                        }

                        DB::table('riwayat')
                            ->where('id', $row->id)
                            ->update($updates);

                        $encrypted++;
                    }
                });
        } catch (Throwable $e) {
            $this->error('Migrasi dihentikan karena enkripsi gagal. Baris yang belum diproses tidak diubah.');

            return self::FAILURE;
        }

        $this->info($dryRun
            ? "Dry-run: {$encrypted} baris plaintext akan dienkripsi, {$skipped} baris sudah ciphertext."
            : "Selesai: {$encrypted} baris dienkripsi, {$skipped} baris dilewati (sudah ciphertext)."
        );

        return self::SUCCESS;
    }
}
