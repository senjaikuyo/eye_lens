<?php

namespace Tests\Feature;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Route;
use Tests\TestCase;

class HardeningTest extends TestCase
{
    public function test_client_ip_comes_from_the_private_reverse_proxy(): void
    {
        Route::get('/_ip', fn () => request()->ip());

        $this->withServerVariables(['REMOTE_ADDR' => '172.18.0.1'])
            ->get('/_ip', ['X-Forwarded-For' => '203.0.113.7'])
            ->assertSee('203.0.113.7');
    }

    public function test_public_clients_cannot_spoof_their_ip(): void
    {
        Route::get('/_ip', fn () => request()->ip());

        $this->withServerVariables(['REMOTE_ADDR' => '198.51.100.9'])
            ->get('/_ip', ['X-Forwarded-For' => '203.0.113.7'])
            ->assertSee('198.51.100.9');
    }

    public function test_exhausting_one_route_does_not_block_another(): void
    {
        config(['cache.default' => 'array']);
        Cache::flush();

        for ($i = 0; $i < 10; $i++) {
            $this->postJson('/api/login', []);
        }

        $this->postJson('/api/login', [])->assertStatus(429);
        $this->postJson('/api/register', [])->assertStatus(422);
    }

    public function test_security_headers_are_sent(): void
    {
        $this->get('/up')
            ->assertHeader('X-Content-Type-Options', 'nosniff')
            ->assertHeader('X-Frame-Options', 'DENY')
            ->assertHeaderMissing('Strict-Transport-Security');

        $this->get('https://localhost/up')->assertHeader('Strict-Transport-Security');
    }

    public function test_api_tokens_expire(): void
    {
        $this->assertSame(60 * 24 * 90, config('sanctum.expiration'));
    }
}
