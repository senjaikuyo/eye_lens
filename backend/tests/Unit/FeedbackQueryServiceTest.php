<?php

namespace Tests\Unit;

use App\Models\Masukan;
use App\Models\User;
use App\Services\FeedbackQueryService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class FeedbackQueryServiceTest extends TestCase
{
    use RefreshDatabase;

    public function test_statistik_dan_pencarian_masukan(): void
    {
        $user = User::factory()->create();
        Masukan::create(['user_id' => $user->id, 'pesan' => 'Suara kurang jelas']);
        Masukan::create(['user_id' => $user->id, 'pesan' => 'Tampilan bagus']);
        $service = new FeedbackQueryService;

        $hasil = $service->paginate(['search' => 'Suara', 'period' => 'all', 'per_page' => 10]);

        $this->assertEquals(2, $service->statistics()['total']);
        $this->assertCount(1, $hasil->items());
    }
}