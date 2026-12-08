<?php

namespace App\Services;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

/**
 * Logika OTP dan reset token untuk alur lupa kata sandi.
 *
 * Seluruh state disimpan di Cache agar tidak menambah tabel baru. Kode OTP
 * hanya disimpan dalam bentuk hash dan token reset tidak pernah dikirim
 * kembali selain sekali saat verifikasi berhasil.
 */
class AuthService
{
    public function normalizeEmail(string $email): string
    {
        return strtolower(trim($email));
    }

    public function otpExpiryMinutes(): int
    {
        return max(1, (int) config('eyelens.otp.expiry_minutes', 5));
    }

    public function resetTokenTtlMinutes(): int
    {
        return max(1, (int) config('eyelens.otp.reset_token_ttl_minutes', 15));
    }

    /**
     * Buat OTP baru. Mengembalikan retry_after saat masih dalam cooldown.
     *
     * @return array{otp: string, retry_after: int|null}
     */
    public function requestOtp(string $email): array
    {
        $cooldownSeconds = max(1, (int) config('eyelens.otp.resend_cooldown_seconds', 60));
        $cooldownKey = $this->cooldownKey($email);

        // Cache::add bersifat atomik: hanya request pertama dalam cooldown
        // yang boleh mengganti OTP untuk email ini.
        $cooldownEndsAt = now()->addSeconds($cooldownSeconds)->getTimestamp();

        if (! Cache::add($cooldownKey, $cooldownEndsAt, $cooldownSeconds)) {
            $retryAfter = max(
                1,
                (int) Cache::get($cooldownKey, $cooldownEndsAt) - now()->getTimestamp()
            );

            return ['otp' => '', 'retry_after' => $retryAfter];
        }

        // OTP dan reset token lama tidak boleh dipakai lagi.
        Cache::forget($this->resetTokenKey($email));
        Cache::forget($this->otpKey($email));

        $otp = (string) random_int(100000, 999999);
        $expiresAt = now()->addMinutes($this->otpExpiryMinutes());

        // Simpan hash OTP, bukan kode aslinya. Payload menyimpan waktu
        // kedaluwarsa agar sisa TTL tidak bertambah saat percobaan salah.
        Cache::put($this->otpKey($email), [
            'otp_hash' => Hash::make($otp),
            'attempts' => 0,
            'expires_at' => $expiresAt->getTimestamp(),
        ], $expiresAt);

        return ['otp' => $otp, 'retry_after' => null];
    }

    /**
     * Verifikasi OTP dan berikan reset token sementara.
     */
    public function verifyOtp(string $email, string $code): string
    {
        $cacheKey = $this->otpKey($email);

        return Cache::lock($cacheKey.':lock', 5)->block(3, function () use ($email, $code, $cacheKey): string {
            $cacheData = Cache::get($cacheKey);

            if (! is_array($cacheData) || ! isset($cacheData['otp_hash'])) {
                throw ValidationException::withMessages([
                    'code' => ['Kode verifikasi tidak valid atau telah kedaluwarsa.'],
                ]);
            }

            if ((int) ($cacheData['expires_at'] ?? 0) <= now()->getTimestamp()) {
                Cache::forget($cacheKey);

                throw ValidationException::withMessages([
                    'code' => ['Kode verifikasi tidak valid atau telah kedaluwarsa.'],
                ]);
            }

            $maxAttempts = max(1, (int) config('eyelens.otp.max_attempts', 5));
            $attempts = (int) ($cacheData['attempts'] ?? 0);

            if ($attempts >= $maxAttempts) {
                Cache::forget($cacheKey);

                throw ValidationException::withMessages([
                    'code' => ['Batas percobaan telah habis. Silakan minta kode baru.'],
                ]);
            }

            if (! Hash::check($code, (string) $cacheData['otp_hash'])) {
                $attempts++;
                $remaining = $maxAttempts - $attempts;

                if ($remaining <= 0) {
                    Cache::forget($cacheKey);

                    throw ValidationException::withMessages([
                        'code' => ['Batas percobaan telah habis. Silakan minta kode baru.'],
                    ]);
                }

                $remainingSeconds = max(
                    1,
                    (int) $cacheData['expires_at'] - now()->getTimestamp()
                );

                Cache::put($cacheKey, [
                    'otp_hash' => $cacheData['otp_hash'],
                    'attempts' => $attempts,
                    'expires_at' => $cacheData['expires_at'],
                ], $remainingSeconds);

                throw ValidationException::withMessages([
                    'code' => ["Kode verifikasi salah. Sisa percobaan: {$remaining}."],
                ]);
            }

            // OTP valid. Hapus OTP terlebih dahulu agar tidak dapat dipakai dua kali.
            Cache::forget($cacheKey);

            $plainResetToken = Str::random(64);

            Cache::put(
                $this->resetTokenKey($email),
                hash('sha256', $plainResetToken),
                now()->addMinutes($this->resetTokenTtlMinutes())
            );

            return $plainResetToken;
        });
    }

    public function assertValidResetToken(string $email, string $plainToken): void
    {
        $cachedTokenHash = Cache::get($this->resetTokenKey($email));

        if (! is_string($cachedTokenHash) || ! hash_equals($cachedTokenHash, hash('sha256', $plainToken))) {
            $this->throwInvalidResetToken();
        }
    }

    /**
     * Konsumsi token secara atomik agar hanya bisa dipakai sekali.
     */
    public function consumeResetToken(string $email, string $plainToken): void
    {
        $consumedTokenHash = Cache::pull($this->resetTokenKey($email));

        if (! is_string($consumedTokenHash) || ! hash_equals($consumedTokenHash, hash('sha256', $plainToken))) {
            $this->throwInvalidResetToken();
        }
    }

    public function forgetResetToken(string $email): void
    {
        Cache::forget($this->resetTokenKey($email));
    }

    private function throwInvalidResetToken(): never
    {
        throw ValidationException::withMessages([
            'reset_token' => ['Sesi reset password tidak valid atau telah kedaluwarsa. Silakan ulangi proses.'],
        ]);
    }

    private function otpKey(string $email): string
    {
        return "pwd_reset:{$email}";
    }

    private function resetTokenKey(string $email): string
    {
        return "pwd_reset_token:{$email}";
    }

    private function cooldownKey(string $email): string
    {
        return "pwd_reset_cooldown:{$email}";
    }
}
