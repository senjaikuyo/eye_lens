<?php

namespace Tests\Unit;

use App\Services\AuthService;
use Illuminate\Validation\ValidationException;
use Tests\TestCase;

class AuthServiceTest extends TestCase
{
    public function test_email_dinormalisasi(): void
    {
        $this->assertEquals('afif@example.com', (new AuthService)->normalizeEmail('  Afif@Example.COM '));
    }

    public function test_otp_baru_enam_digit_dan_cooldown_berlaku(): void
    {
        $service = new AuthService;
        $pertama = $service->requestOtp('a@example.com');
        $kedua = $service->requestOtp('a@example.com');

        $this->assertEquals(6, strlen($pertama['otp']));
        $this->assertNull($pertama['retry_after']);
        $this->assertNotNull($kedua['retry_after']);
    }

    public function test_otp_salah_ditolak(): void
    {
        $service = new AuthService;
        $otp = $service->requestOtp('b@example.com')['otp'];

        $this->expectException(ValidationException::class);
        $service->verifyOtp('b@example.com', $otp === '000000' ? '111111' : '000000');
    }
}