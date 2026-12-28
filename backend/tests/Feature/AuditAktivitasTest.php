<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AuditAktivitasTest extends TestCase
{
    use RefreshDatabase;

    public function test_failed_reset_otp_is_logged_for_registered_user(): void
    {
        $user = User::factory()->create(['email' => 'gagal@example.com']);
        $this->seedOtp('pwd_reset:gagal@example.com', '123456');

        $this->postJson('/api/forgot-password/verify', [
            'email' => 'gagal@example.com',
            'code' => '654321',
        ])->assertStatus(422)->assertJsonValidationErrors(['code']);

        $this->assertDatabaseHas('audit_log', [
            'user_id' => $user->id,
            'who' => 'gagal@example.com',
            'what' => 'VERIFY_OTP',
            'endpoint' => 'api/forgot-password/verify',
            'result' => 'FAILED',
        ]);
        $this->assertDatabaseMissing('audit_log', ['what' => 'VERIFY_OTP', 'result' => 'SUCCESS']);
    }

    public function test_failed_reset_otp_is_logged_for_unknown_email(): void
    {
        $this->postJson('/api/forgot-password/verify', [
            'email' => 'tidakada@example.com',
            'code' => '654321',
        ])->assertStatus(422);

        $this->assertDatabaseHas('audit_log', [
            'user_id' => null,
            'who' => 'unknown',
            'what' => 'VERIFY_OTP',
            'result' => 'FAILED',
        ]);
    }

    public function test_failed_register_otp_is_logged(): void
    {
        $this->seedOtp('reg_otp:baru@example.com', '123456');

        $this->postJson('/api/register/verify-otp', [
            'email' => 'baru@example.com',
            'code' => '654321',
        ])->assertStatus(422)->assertJsonValidationErrors(['code']);

        $this->assertDatabaseHas('audit_log', [
            'who' => 'unknown',
            'what' => 'VERIFY_OTP',
            'endpoint' => 'api/register/verify-otp',
            'result' => 'FAILED',
        ]);
    }

    public function test_mobile_logout_is_logged_and_revokes_token(): void
    {
        $user = User::factory()->create(['email' => 'keluar@example.com']);
        $token = $user->createToken('auth_token')->plainTextToken;

        $this->withToken($token)->postJson('/api/logout')->assertOk();

        $this->assertSame(0, $user->tokens()->count());
        $this->assertDatabaseHas('audit_log', [
            'user_id' => $user->id,
            'who' => 'keluar@example.com',
            'what' => 'USER_LOGOUT',
            'object_name' => 'Mobile Logout API',
            'endpoint' => 'api/logout',
            'result' => 'SUCCESS',
        ]);
    }

    private function seedOtp(string $cacheKey, string $otp): void
    {
        $expiresAt = now()->addMinutes(5);

        Cache::put($cacheKey, [
            'otp_hash' => Hash::make($otp),
            'attempts' => 0,
            'expires_at' => $expiresAt->getTimestamp(),
        ], $expiresAt);
    }
}
