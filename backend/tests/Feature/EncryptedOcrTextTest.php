<?php

namespace Tests\Feature;

use App\Models\Casts\EncryptedOcrText;
use App\Models\Riwayat;
use App\Models\User;
use Illuminate\Contracts\Encryption\DecryptException;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Tests\TestCase;

class EncryptedOcrTextTest extends TestCase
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
            $table->longText('judul');
            $table->longText('isi_teks');
            $table->unsignedInteger('jumlah_kata')->default(0);
            $table->string('sumber')->default('kamera');
            $table->timestamp('waktu')->useCurrent();
            $table->timestamps();
            $table->unique(['user_id', 'client_uuid']);
        });
    }

    private function createRiwayat(
        User $user,
        string $isiTeks,
        string $clientUuid = 'uuid-1',
        string $judul = 'Hasil Scan',
    ): Riwayat {
        $riwayat = new Riwayat([
            'user_id' => $user->id,
            'judul' => $judul,
            'isi_teks' => $isiTeks,
            'jumlah_kata' => 3,
            'sumber' => 'kamera',
            'waktu' => '2026-11-17 10:00:00',
        ]);
        $riwayat->client_uuid = $clientUuid;
        $riwayat->save();

        return $riwayat;
    }

    private function insertLegacyPlaintextRow(User $user, string $isiTeks, string $clientUuid = 'uuid-lama'): int
    {
        return DB::table('riwayat')->insertGetId([
            'user_id' => $user->id,
            'client_uuid' => $clientUuid,
            'judul' => 'Data Lama',
            'isi_teks' => $isiTeks,
            'jumlah_kata' => 3,
            'sumber' => 'kamera',
            'waktu' => '2026-11-17 10:00:00',
            'created_at' => now(),
            'updated_at' => now(),
        ]);
    }

    private function decryptRawWithTestKey(string $raw): string
    {
        $encoded = base64_decode(substr($raw, strlen(EncryptedOcrText::VERSION_PREFIX)), true);
        $nonce = substr((string) $encoded, 0, 12);
        $tag = substr((string) $encoded, 12, 16);
        $payload = substr((string) $encoded, 28);

        return (string) openssl_decrypt(
            $payload,
            'aes-256-gcm',
            hash('sha256', 'test-only-db-encryption-key', true),
            OPENSSL_RAW_DATA,
            $nonce,
            $tag,
        );
    }

    public function test_menyimpan_judul_dan_isi_teks_sebagai_ciphertext_berversi_dan_kolom_operasional_tetap_plaintext(): void
    {
        $user = User::factory()->create();

        $this->createRiwayat($user, 'Teks OCR rahasia');

        $row = DB::table('riwayat')->first();

        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $row->judul);
        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $row->isi_teks);
        $this->assertNotSame('Hasil Scan', $row->judul);
        $this->assertNotSame('Teks OCR rahasia', $row->isi_teks);
        $this->assertSame('uuid-1', $row->client_uuid);
        $this->assertSame('kamera', $row->sumber);
        $this->assertSame(3, (int) $row->jumlah_kata);

        $model = Riwayat::firstOrFail();
        $this->assertSame('Hasil Scan', $model->judul);
        $this->assertSame('Teks OCR rahasia', $model->isi_teks);
    }

    public function test_setiap_enkripsi_memakai_nonce_acak(): void
    {
        $user = User::factory()->create();

        $this->createRiwayat($user, 'Teks sama', 'uuid-a');
        $this->createRiwayat($user, 'Teks sama', 'uuid-b');

        $rows = DB::table('riwayat')->orderBy('id')->get();

        $this->assertNotSame($rows[0]->judul, $rows[1]->judul);
        $this->assertNotSame($rows[0]->isi_teks, $rows[1]->isi_teks);
        $this->assertSame('Hasil Scan', Riwayat::findOrFail(1)->judul);
        $this->assertSame('Teks sama', Riwayat::findOrFail(1)->isi_teks);
        $this->assertSame('Hasil Scan', Riwayat::findOrFail(2)->judul);
        $this->assertSame('Teks sama', Riwayat::findOrFail(2)->isi_teks);
    }

    public function test_ciphertext_dapat_didekripsi_dengan_key_test_secara_langsung(): void
    {
        $user = User::factory()->create();
        $plaintext = 'Hasil OCR: Nama saya Budi';

        $this->createRiwayat($user, $plaintext, 'uuid-1', 'Judul OCR: Budi');

        $row = DB::table('riwayat')->first();

        $this->assertSame('Judul OCR: Budi', $this->decryptRawWithTestKey($row->judul));
        $this->assertSame($plaintext, $this->decryptRawWithTestKey($row->isi_teks));
    }

    public function test_key_salah_menyebabkan_dekripsi_isi_teks_gagal(): void
    {
        $user = User::factory()->create();
        $this->createRiwayat($user, 'Teks OCR rahasia');

        config(['app.db_encryption_key' => 'KunciSalah']);

        $model = Riwayat::firstOrFail();

        $this->expectException(DecryptException::class);
        $this->assertSame('Teks OCR rahasia', $model->isi_teks);
    }

    public function test_key_salah_menyebabkan_dekripsi_judul_gagal(): void
    {
        $user = User::factory()->create();
        $this->createRiwayat($user, 'Teks OCR rahasia');

        config(['app.db_encryption_key' => 'KunciSalah']);

        $model = Riwayat::firstOrFail();

        $this->expectException(DecryptException::class);
        $this->assertSame('Hasil Scan', $model->judul);
    }

    public function test_data_plaintext_lama_judul_dan_isi_teks_tetap_terbaca(): void
    {
        $user = User::factory()->create();
        $this->insertLegacyPlaintextRow($user, 'Teks OCR lama tanpa enkripsi');

        $model = Riwayat::firstOrFail();

        $this->assertSame('Data Lama', $model->judul);
        $this->assertSame('Teks OCR lama tanpa enkripsi', $model->isi_teks);
    }

    public function test_data_plaintext_lama_terenkripsi_saat_disimpan_ulang(): void
    {
        $user = User::factory()->create();
        $this->insertLegacyPlaintextRow($user, 'Teks OCR lama');

        $model = Riwayat::firstOrFail();
        $model->judul = $model->judul;
        $model->isi_teks = $model->isi_teks;
        $model->save();

        $row = DB::table('riwayat')->first();

        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $row->judul);
        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $row->isi_teks);
        $this->assertNotSame('Data Lama', $row->judul);
        $this->assertNotSame('Teks OCR lama', $row->isi_teks);

        $reloaded = Riwayat::firstOrFail();
        $this->assertSame('Data Lama', $reloaded->judul);
        $this->assertSame('Teks OCR lama', $reloaded->isi_teks);
    }

    public function test_menyimpan_ciphertext_yang_sudah_berprefix_tidak_menyebabkan_double_encryption(): void
    {
        $user = User::factory()->create();
        $this->createRiwayat($user, 'Teks OCR');
        $raw = DB::table('riwayat')->first();

        $model = Riwayat::firstOrFail();
        $model->judul = $raw->judul;
        $model->isi_teks = $raw->isi_teks;
        $model->save();

        $after = DB::table('riwayat')->first();

        $this->assertSame($raw->judul, $after->judul);
        $this->assertSame($raw->isi_teks, $after->isi_teks);
        $this->assertSame('Hasil Scan', Riwayat::firstOrFail()->judul);
        $this->assertSame('Teks OCR', Riwayat::firstOrFail()->isi_teks);
    }

    public function test_judul_panjang_255_karakter_tersimpan_utuh_setelah_enkripsi(): void
    {
        $user = User::factory()->create();
        $judul = str_repeat('A', 255);

        $this->createRiwayat($user, 'Teks OCR', 'uuid-1', $judul);

        $raw = (string) DB::table('riwayat')->value('judul');

        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $raw);
        $this->assertGreaterThan(255, strlen($raw));
        $this->assertSame($judul, Riwayat::firstOrFail()->judul);
    }

    public function test_judul_kosong_dan_null_ditangani_aman(): void
    {
        $user = User::factory()->create();
        $this->createRiwayat($user, 'Teks OCR', 'uuid-1', '');

        $this->assertSame('', DB::table('riwayat')->value('judul'));
        $this->assertSame('', Riwayat::firstOrFail()->judul);

        $cast = new EncryptedOcrText;
        $model = new Riwayat;

        $this->assertNull($cast->set($model, 'judul', null, []));
        $this->assertNull($cast->get($model, 'judul', null, []));
    }

    public function test_isi_teks_format_lama_cast_laravel_tetap_terbaca(): void
    {
        $user = User::factory()->create();

        // Baris lama: judul plaintext, isi_teks ciphertext cast bawaan
        // Laravel 'encrypted' (sebelum format v1: ada).
        DB::table('riwayat')->insert([
            'user_id' => $user->id,
            'client_uuid' => 'uuid-format-lama',
            'judul' => 'Judul lama',
            'isi_teks' => Crypt::encryptString('Teks OCR format lama'),
            'jumlah_kata' => 4,
            'sumber' => 'kamera',
            'waktu' => now(),
            'created_at' => now(),
            'updated_at' => now(),
        ]);

        $riwayat = Riwayat::where('client_uuid', 'uuid-format-lama')->firstOrFail();

        $this->assertSame('Judul lama', $riwayat->judul);
        $this->assertSame('Teks OCR format lama', $riwayat->isi_teks);
    }
}
