<?php

namespace Tests\Feature;

use App\Models\Casts\EncryptedOcrText;
use App\Models\Riwayat;
use App\Models\User;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class EncryptLegacyRiwayatTest extends TestCase
{
    /**
     * Skema dibuat manual di SQLite in-memory mengikuti pola SyncControllerTest
     * agar tidak bergantung pada migration view MySQL-only.
     */
    protected function setUp(): void
    {
        parent::setUp();

        Schema::dropIfExists('riwayat');
        Schema::dropIfExists('users');

        Schema::create('users', function (Blueprint $table) {
            $table->id();
            $table->string('name')->nullable();
            $table->string('email')->unique();
            $table->string('password');
            $table->timestamp('email_verified_at')->nullable();
            $table->rememberToken();
            $table->string('role')->default('user');
            $table->timestamps();
        });

        Schema::create('riwayat', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id');
            $table->string('client_uuid');
            $table->longText('judul')->nullable();
            $table->longText('isi_teks');
            $table->unsignedInteger('jumlah_kata')->default(0);
            $table->string('sumber')->default('kamera');
            $table->timestamp('waktu')->useCurrent();
            $table->timestamps();
            $table->unique(['user_id', 'client_uuid']);
        });
    }

    private function insertRow(User $user, string $isiTeks, string $clientUuid, ?string $judul = 'Riwayat'): int
    {
        return DB::table('riwayat')->insertGetId([
            'user_id' => $user->id,
            'client_uuid' => $clientUuid,
            'judul' => $judul,
            'isi_teks' => $isiTeks,
            'jumlah_kata' => 2,
            'sumber' => 'kamera',
            'waktu' => '2026-11-17 10:00:00',
            'created_at' => now(),
            'updated_at' => now(),
        ]);
    }

    public function test_perintah_mengenkripsi_judul_dan_isi_teks_plaintext_lama_dan_melewati_yang_sudah_ciphertext(): void
    {
        $user = User::factory()->create();
        $legacyId = $this->insertRow($user, 'Teks lama plaintext', 'uuid-lama', 'Judul lama plaintext');

        $baru = new Riwayat([
            'user_id' => $user->id,
            'judul' => 'Judul baru',
            'isi_teks' => 'Teks baru',
            'jumlah_kata' => 2,
            'sumber' => 'kamera',
            'waktu' => '2026-11-17 10:00:00',
        ]);
        $baru->client_uuid = 'uuid-baru';
        $baru->save();
        $existing = DB::table('riwayat')->where('client_uuid', 'uuid-baru')->first();

        $this->artisan('riwayat:encrypt-legacy')
            ->expectsOutputToContain('1 baris dienkripsi, 1 baris dilewati')
            ->assertSuccessful();

        $legacyRow = DB::table('riwayat')->where('id', $legacyId)->first();
        $existingRow = DB::table('riwayat')->where('client_uuid', 'uuid-baru')->first();

        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $legacyRow->judul);
        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $legacyRow->isi_teks);
        $this->assertNotSame('Judul lama plaintext', $legacyRow->judul);
        $this->assertNotSame('Teks lama plaintext', $legacyRow->isi_teks);

        $legacyModel = Riwayat::findOrFail($legacyId);
        $this->assertSame('Judul lama plaintext', $legacyModel->judul);
        $this->assertSame('Teks lama plaintext', $legacyModel->isi_teks);

        $this->assertSame($existing->judul, $existingRow->judul);
        $this->assertSame($existing->isi_teks, $existingRow->isi_teks);

        $existingModel = Riwayat::where('client_uuid', 'uuid-baru')->firstOrFail();
        $this->assertSame('Judul baru', $existingModel->judul);
        $this->assertSame('Teks baru', $existingModel->isi_teks);
    }

    public function test_perintah_hanya_mengenkripsi_judul_jika_isi_teks_sudah_ciphertext(): void
    {
        $user = User::factory()->create();
        $cipher = new EncryptedOcrText;
        $id = $this->insertRow($user, $cipher->encrypt('Teks sudah terenkripsi'), 'uuid-campuran', 'Judul masih plaintext');
        $isiSebelum = (string) DB::table('riwayat')->where('id', $id)->value('isi_teks');

        $this->artisan('riwayat:encrypt-legacy')
            ->expectsOutputToContain('1 baris dienkripsi, 0 baris dilewati')
            ->assertSuccessful();

        $row = DB::table('riwayat')->where('id', $id)->first();

        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $row->judul);
        $this->assertSame($isiSebelum, $row->isi_teks);
        $this->assertSame('Judul masih plaintext', Riwayat::findOrFail($id)->judul);
        $this->assertSame('Teks sudah terenkripsi', Riwayat::findOrFail($id)->isi_teks);
    }

    public function test_perintah_dapat_dijalankan_berulang_tanpa_double_encryption(): void
    {
        $user = User::factory()->create();
        $this->insertRow($user, 'Teks lama plaintext', 'uuid-lama', 'Judul lama plaintext');

        $this->artisan('riwayat:encrypt-legacy')->assertSuccessful();
        $firstRun = DB::table('riwayat')->first();

        $this->artisan('riwayat:encrypt-legacy')
            ->expectsOutputToContain('0 baris dienkripsi, 1 baris dilewati')
            ->assertSuccessful();

        $secondRun = DB::table('riwayat')->first();

        $this->assertSame($firstRun->judul, $secondRun->judul);
        $this->assertSame($firstRun->isi_teks, $secondRun->isi_teks);
        $this->assertSame(1, substr_count($secondRun->judul, EncryptedOcrText::VERSION_PREFIX));
        $this->assertSame(1, substr_count($secondRun->isi_teks, EncryptedOcrText::VERSION_PREFIX));

        $model = Riwayat::firstOrFail();
        $this->assertSame('Judul lama plaintext', $model->judul);
        $this->assertSame('Teks lama plaintext', $model->isi_teks);
    }

    public function test_dry_run_tidak_mengubah_judul_maupun_isi_teks(): void
    {
        $user = User::factory()->create();
        $id = $this->insertRow($user, 'Teks lama plaintext', 'uuid-lama', 'Judul lama plaintext');

        $this->artisan('riwayat:encrypt-legacy', ['--dry-run' => true])
            ->expectsOutputToContain('Dry-run: 1 baris plaintext akan dienkripsi')
            ->assertSuccessful();

        $row = DB::table('riwayat')->where('id', $id)->first();

        $this->assertSame('Judul lama plaintext', $row->judul);
        $this->assertSame('Teks lama plaintext', $row->isi_teks);
    }

    public function test_judul_kosong_dan_null_dilewati_dengan_aman(): void
    {
        $user = User::factory()->create();
        $cipher = new EncryptedOcrText;
        $kosongId = $this->insertRow($user, $cipher->encrypt('Teks terenkripsi'), 'uuid-kosong', '');
        $nullId = $this->insertRow($user, $cipher->encrypt('Teks terenkripsi lain'), 'uuid-null', null);

        $this->artisan('riwayat:encrypt-legacy')
            ->expectsOutputToContain('0 baris dienkripsi, 2 baris dilewati')
            ->assertSuccessful();

        $this->assertSame('', DB::table('riwayat')->where('id', $kosongId)->value('judul'));
        $this->assertNull(DB::table('riwayat')->where('id', $nullId)->value('judul'));
        $this->assertSame('', Riwayat::findOrFail($kosongId)->judul);
        $this->assertNull(Riwayat::findOrFail($nullId)->judul);
    }

    public function test_kegagalan_enkripsi_tidak_mengubah_data(): void
    {
        $user = User::factory()->create();
        $id = $this->insertRow($user, 'Teks lama plaintext', 'uuid-lama', 'Judul lama plaintext');

        config(['app.db_encryption_key' => '']);

        $this->artisan('riwayat:encrypt-legacy')
            ->expectsOutputToContain('Migrasi dihentikan')
            ->assertFailed();

        $row = DB::table('riwayat')->where('id', $id)->first();

        $this->assertSame('Judul lama plaintext', $row->judul);
        $this->assertSame('Teks lama plaintext', $row->isi_teks);
    }

    public function test_perintah_mengonversi_isi_teks_format_lama_cast_laravel(): void
    {
        $user = User::factory()->create();
        $id = $this->insertRow(
            $user,
            Crypt::encryptString('Teks OCR format lama'),
            'uuid-format-lama',
            'Judul lama plaintext',
        );

        $this->artisan('riwayat:encrypt-legacy')->assertSuccessful();

        $row = DB::table('riwayat')->where('id', $id)->first();
        $this->assertStringStartsWith('v1:', $row->judul);
        $this->assertStringStartsWith('v1:', $row->isi_teks);

        $riwayat = Riwayat::findOrFail($id);
        $this->assertSame('Judul lama plaintext', $riwayat->judul);
        $this->assertSame('Teks OCR format lama', $riwayat->isi_teks);
    }
}
