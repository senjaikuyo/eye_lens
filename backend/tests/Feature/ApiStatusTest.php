<?php

namespace Tests\Feature;

use App\Models\Masukan;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ApiStatusTest extends TestCase
{
    use RefreshDatabase;

    public function test_get_all_masukan_oleh_admin_200(): void
    {
        $admin = User::factory()->admin()->create();
        Masukan::create(['user_id' => $admin->id, 'pesan' => 'Bagus']);
        Sanctum::actingAs($admin);

        $this->getJson('/api/admin/masukan')->assertStatus(200)->assertJsonCount(1, 'data');
    }

    public function test_get_profil_200(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $this->getJson('/api/me')->assertOk()->assertJson(['user' => ['id' => $user->id]]);
    }

    public function test_post_masukan_201(): void
    {
        Sanctum::actingAs(User::factory()->create());

        $this->postJson('/api/masukan', ['pesan' => 'Mantap'])->assertCreated();
        $this->assertDatabaseHas('masukan', ['pesan' => 'Mantap']);
    }

    public function test_put_pengaturan_200(): void
    {
        Sanctum::actingAs(User::factory()->create());

        $this->putJson('/api/pengaturan', [
            'tema' => 'gelap', 'ukuran_teks' => 18, 'warna_kursor' => 'kuning', 'kontras' => 'normal',
            'otomatis_putar' => true, 'kecepatan_suara' => 1, 'bahasa_suara' => 'id-ID',
            'mode_pembacaan' => 'otomatis', 'bahasa_aplikasi' => 'id', 'terakhir_diperbarui' => now()->toIso8601String(),
        ])->assertOk();
        $this->assertDatabaseHas('pengaturan', ['tema' => 'gelap']);
    }

    public function test_validasi_masukan_kosong_422(): void
    {
        Sanctum::actingAs(User::factory()->create());

        $this->postJson('/api/masukan', [])->assertStatus(422)->assertJsonValidationErrors(['pesan']);
    }

    public function test_endpoint_tidak_terdaftar_404(): void
    {
        $this->getJson('/api/riwayat/999')->assertNotFound();
    }

    public function test_tanpa_token_401(): void
    {
        $this->getJson('/api/me')->assertStatus(401);
    }
}