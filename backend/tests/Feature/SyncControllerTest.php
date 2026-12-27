<?php

namespace Tests\Feature;

use App\Models\Casts\EncryptedOcrText;
use App\Models\Pengaturan;
use App\Models\Riwayat;
use App\Models\User;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class SyncControllerTest extends TestCase
{
    /**
     * Skema dibuat manual di SQLite in-memory agar test ini tidak bergantung
     * pada migration lama `v_public_users` yang memakai CREATE OR REPLACE VIEW
     * (tidak didukung SQLite). Tidak ada file atau data proyek yang diubah.
     */
    protected function setUp(): void
    {
        parent::setUp();

        Schema::dropIfExists('audit_log');
        Schema::dropIfExists('pengaturan');
        Schema::dropIfExists('riwayat');
        Schema::dropIfExists('users');

        Schema::create('users', function (Blueprint $table) {
            $table->id();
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

        Schema::create('pengaturan', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->unique()->constrained('users')->cascadeOnDelete();
            $table->string('tema')->default('sistem');
            $table->unsignedInteger('ukuran_teks')->default(18);
            $table->string('warna_kursor')->default('#FACC15');
            $table->string('kontras')->default('normal');
            $table->boolean('otomatis_putar')->default(true);
            $table->float('kecepatan_suara')->default(1.0);
            $table->string('bahasa_suara')->default('id-ID');
            $table->string('mode_pembacaan')->default('otomatis');
            $table->string('bahasa_aplikasi')->default('id');
            $table->timestamp('terakhir_diperbarui')->useCurrent();
            $table->json('field_timestamps')->nullable();
            $table->timestamps();
        });

        // Skema audit_log mengikuti hasil migrasi terbaru: kolom lama
        // (aktor/aksi/objek/timestamp) sudah diganti who/what/event_time.
        Schema::create('audit_log', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->nullable();
            $table->string('audit_id', 50)->nullable();
            $table->string('who', 100)->nullable();
            $table->string('what', 100)->nullable();
            $table->dateTime('event_time')->nullable();
            $table->string('endpoint', 255)->nullable();
            $table->string('object_name', 255)->nullable();
            $table->string('result', 20)->default('SUCCESS');
            $table->string('db_user', 100)->nullable();
            $table->string('request_id', 100)->nullable();
        });
    }

    private function fieldTimestamps(string $default, array $overrides = []): array
    {
        $fields = [
            'tema', 'ukuran_teks', 'warna_kursor', 'kontras',
            'otomatis_putar', 'kecepatan_suara', 'bahasa_suara', 'bahasa_aplikasi',
        ];

        return array_merge(array_fill_keys($fields, $default), $overrides);
    }

    private function payload(string $clientUuid, string $judul = 'Hasil Scan'): array
    {
        return [
            'riwayat' => [
                [
                    'client_uuid' => $clientUuid,
                    'judul' => $judul,
                    'isi_teks' => 'Teks hasil pemindaian',
                    'jumlah_kata' => 4,
                    'sumber' => 'kamera',
                    'waktu' => '2026-11-17T10:00:00',
                ],
            ],
        ];
    }

    private function pengaturanPayload(array $overrides = []): array
    {
        return array_merge([
            'tema' => 'sistem',
            'ukuran_teks' => 18,
            'warna_kursor' => '#FACC15',
            'kontras' => 'normal',
            'otomatis_putar' => true,
            'kecepatan_suara' => 1.0,
            'bahasa_suara' => 'id-ID',
            'bahasa_aplikasi' => 'id',
            'terakhir_diperbarui' => '2026-11-17T10:00:00.000000Z',
        ], $overrides);
    }

    public function test_sync_requires_authentication(): void
    {
        $this->postJson('/api/sync', $this->payload('uuid-401'))
            ->assertStatus(401);

        $this->assertDatabaseCount('riwayat', 0);
    }

    public function test_sync_stores_data_and_returns_acknowledged_uuid(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $this->postJson('/api/sync', $this->payload('uuid-sukses'))
            ->assertOk()
            ->assertJson([
                'status' => 'success',
                'synced_riwayat' => ['uuid-sukses'],
            ]);

        $this->assertDatabaseHas('riwayat', [
            'user_id' => $user->id,
            'client_uuid' => 'uuid-sukses',
        ]);
        $this->assertSame(
            'Hasil Scan',
            Riwayat::where('client_uuid', 'uuid-sukses')->firstOrFail()->judul,
        );

        $this->assertDatabaseHas('audit_log', [
            'user_id' => $user->id,
            'what' => 'SYNC_RIWAYAT',
            'result' => 'SUCCESS',
        ]);
    }

    public function test_resending_same_uuid_does_not_duplicate_data(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $this->postJson('/api/sync', $this->payload('uuid-idempoten', 'Judul Awal'))
            ->assertOk();
        $this->postJson('/api/sync', $this->payload('uuid-idempoten', 'Judul Diperbarui'))
            ->assertOk();

        $this->assertDatabaseCount('riwayat', 1);
        $this->assertDatabaseHas('riwayat', [
            'user_id' => $user->id,
            'client_uuid' => 'uuid-idempoten',
        ]);
        $this->assertSame(
            'Judul Diperbarui',
            Riwayat::where('client_uuid', 'uuid-idempoten')->firstOrFail()->judul,
        );
    }

    public function test_sync_stores_isi_teks_as_ciphertext_and_model_decrypts_it(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $this->postJson('/api/sync', $this->payload('uuid-enkripsi'))->assertOk();

        $raw = (string) DB::table('riwayat')
            ->where('client_uuid', 'uuid-enkripsi')
            ->value('isi_teks');

        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $raw);
        $this->assertNotSame('Teks hasil pemindaian', $raw);
        $this->assertSame(
            'Teks hasil pemindaian',
            Riwayat::where('client_uuid', 'uuid-enkripsi')->firstOrFail()->isi_teks,
        );
    }

    public function test_sync_stores_judul_as_ciphertext_and_model_decrypts_it(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $response = $this->postJson('/api/sync', $this->payload('uuid-judul-enkripsi'))->assertOk();

        $raw = (string) DB::table('riwayat')
            ->where('client_uuid', 'uuid-judul-enkripsi')
            ->value('judul');

        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $raw);
        $this->assertNotSame('Hasil Scan', $raw);
        $this->assertSame(
            'Hasil Scan',
            Riwayat::where('client_uuid', 'uuid-judul-enkripsi')->firstOrFail()->judul,
        );
        $this->assertStringNotContainsString(EncryptedOcrText::VERSION_PREFIX, (string) $response->getContent());
    }

    public function test_resending_same_uuid_does_not_double_encrypt_isi_teks(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $this->postJson('/api/sync', $this->payload('uuid-double-enkripsi'))->assertOk();
        $this->postJson('/api/sync', $this->payload('uuid-double-enkripsi'))->assertOk();

        $raw = DB::table('riwayat')
            ->where('client_uuid', 'uuid-double-enkripsi')
            ->first();

        $this->assertSame(1, substr_count((string) $raw->judul, EncryptedOcrText::VERSION_PREFIX));
        $this->assertSame(1, substr_count((string) $raw->isi_teks, EncryptedOcrText::VERSION_PREFIX));

        $model = Riwayat::where('client_uuid', 'uuid-double-enkripsi')->firstOrFail();
        $this->assertSame('Hasil Scan', $model->judul);
        $this->assertSame('Teks hasil pemindaian', $model->isi_teks);
    }

    public function test_same_uuid_from_different_users_is_kept_separate(): void
    {
        $userA = User::factory()->create();
        $userB = User::factory()->create();

        Sanctum::actingAs($userA);
        $this->postJson('/api/sync', $this->payload('uuid-bersama', 'Milik A'))->assertOk();

        Sanctum::actingAs($userB);
        $this->postJson('/api/sync', $this->payload('uuid-bersama', 'Milik B'))->assertOk();

        $this->assertDatabaseCount('riwayat', 2);
        $this->assertDatabaseHas('riwayat', [
            'user_id' => $userA->id,
            'client_uuid' => 'uuid-bersama',
        ]);
        $this->assertDatabaseHas('riwayat', [
            'user_id' => $userB->id,
            'client_uuid' => 'uuid-bersama',
        ]);
        $this->assertSame(
            'Milik A',
            Riwayat::where('user_id', $userA->id)->where('client_uuid', 'uuid-bersama')->firstOrFail()->judul,
        );
        $this->assertSame(
            'Milik B',
            Riwayat::where('user_id', $userB->id)->where('client_uuid', 'uuid-bersama')->firstOrFail()->judul,
        );
    }

    public function test_invalid_payload_is_rejected_without_writing_data(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $payload = $this->payload('uuid-invalid');
        unset($payload['riwayat'][0]['isi_teks']);

        $this->postJson('/api/sync', $payload)
            ->assertStatus(422)
            ->assertJsonValidationErrors('riwayat.0.isi_teks');

        $this->assertDatabaseCount('riwayat', 0);
        $this->assertDatabaseCount('audit_log', 0);
    }

    public function test_user_id_from_payload_is_ignored(): void
    {
        $authenticatedUser = User::factory()->create();
        $otherUser = User::factory()->create();
        Sanctum::actingAs($authenticatedUser);

        $payload = $this->payload('uuid-spoof');
        $payload['user_id'] = $otherUser->id;
        $payload['riwayat'][0]['user_id'] = $otherUser->id;

        $this->postJson('/api/sync', $payload)->assertOk();

        $this->assertDatabaseHas('riwayat', [
            'client_uuid' => 'uuid-spoof',
            'user_id' => $authenticatedUser->id,
        ]);
        $this->assertDatabaseMissing('riwayat', [
            'client_uuid' => 'uuid-spoof',
            'user_id' => $otherUser->id,
        ]);
    }

    public function test_reading_mode_is_stored_through_sync(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $payload = $this->payload('uuid-mode');
        $payload['pengaturan'] = $this->pengaturanPayload([
            'mode_pembacaan' => 'offline',
            'terakhir_diperbarui' => '2026-11-17T12:00:00.000000Z',
        ]);

        $this->postJson('/api/sync', $payload)
            ->assertOk()
            ->assertJsonPath('pengaturan.mode_pembacaan', 'offline');
    }

    public function test_newer_local_pengaturan_is_stored(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $payload = $this->payload('uuid-pengaturan-baru');
        $payload['pengaturan'] = $this->pengaturanPayload([
            'tema' => 'dark',
            'ukuran_teks' => 24,
            'terakhir_diperbarui' => '2026-11-17T12:00:00.000000Z',
        ]);

        $this->postJson('/api/sync', $payload)
            ->assertOk()
            ->assertJsonPath('pengaturan.tema', 'dark')
            ->assertJsonPath('pengaturan.ukuran_teks', 24);

        $this->assertDatabaseHas('pengaturan', [
            'user_id' => $user->id,
            'tema' => 'dark',
            'ukuran_teks' => 24,
        ]);
    }

    public function test_older_local_pengaturan_does_not_overwrite_newer_server_value(): void
    {
        $user = User::factory()->create();
        Pengaturan::create([
            'user_id' => $user->id,
            'tema' => 'terang-server',
            'ukuran_teks' => 20,
            'warna_kursor' => '#FFFFFF',
            'kontras' => 'normal',
            'otomatis_putar' => true,
            'kecepatan_suara' => 1.0,
            'bahasa_suara' => 'id-ID',
            'bahasa_aplikasi' => 'id',
            'terakhir_diperbarui' => '2026-11-17T12:00:00.000000Z',
        ]);
        Sanctum::actingAs($user);

        $payload = $this->payload('uuid-pengaturan-lama');
        $payload['pengaturan'] = $this->pengaturanPayload([
            'tema' => 'gelap-lokal',
            'terakhir_diperbarui' => '2026-11-17T11:00:00.000000Z',
        ]);

        $this->postJson('/api/sync', $payload)
            ->assertOk()
            ->assertJsonPath('pengaturan.tema', 'terang-server');

        $this->assertDatabaseHas('pengaturan', [
            'user_id' => $user->id,
            'tema' => 'terang-server',
        ]);
        $this->assertDatabaseMissing('pengaturan', [
            'user_id' => $user->id,
            'tema' => 'gelap-lokal',
        ]);
    }

    public function test_newer_field_updates_only_that_field(): void
    {
        $user = User::factory()->create();
        Pengaturan::create([
            'user_id' => $user->id,
            'tema' => 'server-tema',
            'ukuran_teks' => 30,
            'warna_kursor' => '#FFFFFF',
            'kontras' => 'normal',
            'otomatis_putar' => true,
            'kecepatan_suara' => 1.0,
            'bahasa_suara' => 'id-ID',
            'bahasa_aplikasi' => 'id',
            'terakhir_diperbarui' => '2026-11-17T12:00:00.000000Z',
            'field_timestamps' => $this->fieldTimestamps('2026-11-17T12:00:00.000000Z', [
                'ukuran_teks' => '2026-11-17T09:00:00.000000Z',
            ]),
        ]);
        Sanctum::actingAs($user);

        $payload = $this->payload('uuid-per-field');
        $payload['pengaturan'] = $this->pengaturanPayload([
            'tema' => 'lokal-tema-baru',
            'ukuran_teks' => 14,
            'terakhir_diperbarui' => '2026-11-17T13:00:00.000000Z',
            'field_timestamps' => $this->fieldTimestamps('2026-11-17T07:00:00.000000Z', [
                'tema' => '2026-11-17T13:00:00.000000Z',
                'ukuran_teks' => '2026-11-17T08:00:00.000000Z',
            ]),
        ]);

        $this->postJson('/api/sync', $payload)
            ->assertOk()
            ->assertJsonPath('pengaturan.tema', 'lokal-tema-baru')
            ->assertJsonPath('pengaturan.ukuran_teks', 30);

        $this->assertDatabaseHas('pengaturan', [
            'user_id' => $user->id,
            'tema' => 'lokal-tema-baru',
            'ukuran_teks' => 30,
        ]);
    }

    public function test_equal_field_timestamp_keeps_server_value(): void
    {
        $user = User::factory()->create();
        Pengaturan::create([
            'user_id' => $user->id,
            'tema' => 'server-tema',
            'ukuran_teks' => 20,
            'warna_kursor' => '#FFFFFF',
            'kontras' => 'normal',
            'otomatis_putar' => true,
            'kecepatan_suara' => 1.0,
            'bahasa_suara' => 'id-ID',
            'bahasa_aplikasi' => 'id',
            'terakhir_diperbarui' => '2026-11-17T12:00:00.000000Z',
            'field_timestamps' => $this->fieldTimestamps('2026-11-17T12:00:00.000000Z'),
        ]);
        Sanctum::actingAs($user);

        $payload = $this->payload('uuid-timestamp-sama');
        $payload['pengaturan'] = $this->pengaturanPayload([
            'tema' => 'lokal-tema',
            'terakhir_diperbarui' => '2026-11-17T12:00:00.000000Z',
            'field_timestamps' => $this->fieldTimestamps('2026-11-17T12:00:00.000000Z'),
        ]);

        $this->postJson('/api/sync', $payload)
            ->assertOk()
            ->assertJsonPath('pengaturan.tema', 'server-tema');

        $this->assertDatabaseHas('pengaturan', [
            'user_id' => $user->id,
            'tema' => 'server-tema',
        ]);
    }

    public function test_invalid_field_timestamps_are_rejected(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $payload = $this->payload('uuid-field-timestamp-invalid');
        $payload['pengaturan'] = $this->pengaturanPayload([
            'field_timestamps' => ['tema' => 'bukan-tanggal'],
        ]);

        $this->postJson('/api/sync', $payload)
            ->assertStatus(422)
            ->assertJsonValidationErrors('pengaturan.field_timestamps.tema');

        $this->assertDatabaseCount('riwayat', 0);
        $this->assertDatabaseCount('pengaturan', 0);
    }

    public function test_invalid_pengaturan_is_rejected_without_writing_data(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $payload = $this->payload('uuid-pengaturan-invalid');
        $payload['pengaturan'] = $this->pengaturanPayload([
            'ukuran_teks' => 'besar',
        ]);

        $this->postJson('/api/sync', $payload)
            ->assertStatus(422)
            ->assertJsonValidationErrors('pengaturan.ukuran_teks');

        $this->assertDatabaseCount('riwayat', 0);
        $this->assertDatabaseCount('pengaturan', 0);
        $this->assertDatabaseCount('audit_log', 0);
    }

    public function test_long_judul_within_limit_is_stored_as_ciphertext_and_decrypted(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $judul = str_repeat('A', 255);
        $payload = ['riwayat' => [[
            'client_uuid' => 'uuid-judul-panjang',
            'judul' => $judul,
            'isi_teks' => 'Teks hasil pemindaian',
            'jumlah_kata' => 4,
            'sumber' => 'kamera',
            'waktu' => '2026-11-17T10:00:00',
        ]]];

        $this->postJson('/api/sync', $payload)
            ->assertOk()
            ->assertJsonPath('status', 'success')
            ->assertJsonPath('synced_riwayat', ['uuid-judul-panjang']);

        $raw = (string) DB::table('riwayat')
            ->where('client_uuid', 'uuid-judul-panjang')
            ->value('judul');

        $this->assertStringStartsWith(EncryptedOcrText::VERSION_PREFIX, $raw);
        $this->assertGreaterThan(255, strlen($raw));
        $this->assertNotSame($judul, $raw);
        $this->assertSame(
            $judul,
            Riwayat::where('client_uuid', 'uuid-judul-panjang')->firstOrFail()->judul,
        );
    }

    public function test_history_text_can_be_downloaded_by_its_owner_only(): void
    {
        $owner = User::factory()->create();
        Sanctum::actingAs($owner);
        $this->postJson('/api/sync', $this->payload('uuid-milik-a'))->assertOk();

        $this->getJson('/api/riwayat')
            ->assertOk()
            ->assertJsonPath('riwayat.0.client_uuid', 'uuid-milik-a')
            ->assertJsonPath('riwayat.0.judul', 'Hasil Scan');

        Sanctum::actingAs(User::factory()->create());
        $this->getJson('/api/riwayat')->assertOk()->assertJsonCount(0, 'riwayat');
    }

    public function test_history_can_only_be_deleted_by_its_owner(): void
    {
        $owner = User::factory()->create();
        Sanctum::actingAs($owner);
        $this->postJson('/api/sync', $this->payload('uuid-satu'))->assertOk();
        $this->postJson('/api/sync', $this->payload('uuid-dua'))->assertOk();

        Sanctum::actingAs(User::factory()->create());
        $this->deleteJson('/api/riwayat/uuid-satu')->assertOk();
        $this->deleteJson('/api/riwayat')->assertOk();
        $this->assertDatabaseCount('riwayat', 2);

        Sanctum::actingAs($owner);
        $this->deleteJson('/api/riwayat/uuid-satu')->assertOk();
        $this->assertDatabaseCount('riwayat', 1);
        $this->deleteJson('/api/riwayat')->assertOk();
        $this->assertDatabaseCount('riwayat', 0);
    }
}
