<?php

namespace App\Services;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

/**
 * Logika OTP dan token sementara untuk alur lupa kata sandi dan registrasi.
 *
 * Seluruh state disimpan di Cache agar tidak menambah tabel baru. Kode OTP
 * hanya disimpan dalam bentuk hash dan token sementara tidak pernah dikirim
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
    public function requestOtp(string $email, string $purpose = 'reset'): array
    {
        $cooldownSeconds = max(1, (int) config('eyelens.otp.resend_cooldown_seconds', 60));
        $cooldownKey = $this->cooldownKey($email, $purpose);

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

        // OTP dan token lama untuk purpose ini tidak boleh dipakai lagi.
        Cache::forget($this->tokenKey($email, $purpose));
        Cache::forget($this->otpKey($email, $purpose));

        $otp = (string) random_int(100000, 999999);
        $expiresAt = now()->addMinutes($this->otpExpiryMinutes());

        // Simpan hash OTP, bukan kode aslinya. Payload menyimpan waktu
        // kedaluwarsa agar sisa TTL tidak bertambah saat percobaan salah.
        Cache::put($this->otpKey($email, $purpose), [
            'otp_hash' => Hash::make($otp),
            'attempts' => 0,
            'expires_at' => $expiresAt->getTimestamp(),
        ], $expiresAt);

        return ['otp' => $otp, 'retry_after' => null];
    }

    /**
     * Verifikasi OTP dan berikan token sementara.
     */
    public function verifyOtp(string $email, string $code, string $purpose = 'reset'): string
    {
        $cacheKey = $this->otpKey($email, $purpose);

        return Cache::lock($cacheKey.':lock', 5)->block(3, function () use ($email, $code, $cacheKey, $purpose): string {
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

            $plainToken = Str::random(64);

            Cache::put(
                $this->tokenKey($email, $purpose),
                hash('sha256', $plainToken),
                now()->addMinutes($this->resetTokenTtlMinutes())
            );

            return $plainToken;
        });
    }

    public function assertValidResetToken(string $email, string $plainToken): void
    {
        $cachedTokenHash = Cache::get($this->tokenKey($email, 'reset'));

        if (! is_string($cachedTokenHash) || ! hash_equals($cachedTokenHash, hash('sha256', $plainToken))) {
            $this->throwInvalidResetToken();
        }
    }

    /**
     * Konsumsi token reset secara atomik agar hanya bisa dipakai sekali.
     */
    public function consumeResetToken(string $email, string $plainToken): void
    {
        $consumedTokenHash = Cache::pull($this->tokenKey($email, 'reset'));

        if (! is_string($consumedTokenHash) || ! hash_equals($consumedTokenHash, hash('sha256', $plainToken))) {
            $this->throwInvalidResetToken();
        }
    }

    public function forgetResetToken(string $email): void
    {
        Cache::forget($this->tokenKey($email, 'reset'));
    }

    /**
     * Konsumsi token verifikasi registrasi secara atomik agar hanya bisa dipakai sekali.
     */
    public function consumeRegistrationToken(string $email, string $plainToken): void
    {
        $consumedTokenHash = Cache::pull($this->tokenKey($email, 'register'));

        if (! is_string($consumedTokenHash) || ! hash_equals($consumedTokenHash, hash('sha256', $plainToken))) {
            throw ValidationException::withMessages([
                'registration_token' => ['Sesi verifikasi pendaftaran tidak valid atau telah kedaluwarsa. Silakan ulangi verifikasi OTP.'],
            ]);
        }
    }

    private function throwInvalidResetToken(): never
    {
        throw ValidationException::withMessages([
            'reset_token' => ['Sesi reset password tidak valid atau telah kedaluwarsa. Silakan ulangi proses.'],
        ]);
    }

    private function otpKey(string $email, string $purpose = 'reset'): string
    {
        return $purpose === 'register' ? "reg_otp:{$email}" : "pwd_reset:{$email}";
    }

    private function tokenKey(string $email, string $purpose = 'reset'): string
    {
        return $purpose === 'register' ? "reg_token:{$email}" : "pwd_reset_token:{$email}";
    }

    private function cooldownKey(string $email, string $purpose = 'reset'): string
    {
        return $purpose === 'register' ? "reg_otp_cooldown:{$email}" : "pwd_reset_cooldown:{$email}";
    }
}