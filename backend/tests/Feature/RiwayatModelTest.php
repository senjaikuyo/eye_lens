<?php

namespace Tests\Feature;

use App\Models\Riwayat;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class RiwayatModelTest extends TestCase
{
    use RefreshDatabase;

    private function buatRiwayat(): Riwayat
    {
        $riwayat = new Riwayat([
            'user_id' => User::factory()->create()->id,
            'judul' => 'Struk belanja',
            'isi_teks' => 'Total 25000',
            'jumlah_kata' => 2,
            'sumber' => 'kamera',
            'waktu' => now(),
        ]);
        $riwayat->client_uuid = 'uuid-1';
        $riwayat->save();

        return $riwayat;
    }

    public function test_create_dan_read_riwayat(): void
    {
        $riwayat = $this->buatRiwayat();

        $this->assertDatabaseCount('riwayat', 1);
        $this->assertDatabaseHas('riwayat', ['id' => $riwayat->id, 'sumber' => 'kamera']);
        $this->assertEquals('Total 25000', Riwayat::find($riwayat->id)->isi_teks);
    }

    public function test_update_riwayat(): void
    {
        $riwayat = $this->buatRiwayat();
        $riwayat->update(['sumber' => 'galeri']);

        $this->assertDatabaseHas('riwayat', ['id' => $riwayat->id, 'sumber' => 'galeri']);
    }

    public function test_delete_riwayat(): void
    {
        $riwayat = $this->buatRiwayat();
        $riwayat->delete();

        $this->assertDatabaseMissing('riwayat', ['id' => $riwayat->id]);
    }
}