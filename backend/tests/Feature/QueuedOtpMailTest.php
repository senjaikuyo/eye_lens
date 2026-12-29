<?php

namespace Tests\Feature;

use App\Mail\RegisterOtpMail;
use App\Mail\ResetPasswordOtpMail;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Mail;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class QueuedOtpMailTest extends TestCase
{
    use RefreshDatabase;

    /**
     * @param  class-string<RegisterOtpMail|ResetPasswordOtpMail>  $mailable
     */
    #[DataProvider('otpMailables')]
    public function test_queued_otp_mail_keeps_the_code_unreadable_in_the_jobs_table(string $mailable): void
    {
        config(['queue.default' => 'database']);

        Mail::to('uji@example.com')->send(new $mailable('483920'));

        $payload = DB::table('jobs')->value('payload');

        $this->assertStringContainsString(class_basename($mailable), $payload);
        $this->assertStringNotContainsString('483920', $payload);
    }

    /**
     * @return array<string, array{class-string}>
     */
    public static function otpMailables(): array
    {
        return [
            'registrasi' => [RegisterOtpMail::class],
            'reset kata sandi' => [ResetPasswordOtpMail::class],
        ];
    }
}
