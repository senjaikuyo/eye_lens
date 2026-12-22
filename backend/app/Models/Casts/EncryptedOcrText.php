<?php

namespace App\Models\Casts;

use Illuminate\Contracts\Database\Eloquent\Castable;
use Illuminate\Contracts\Database\Eloquent\CastsAttributes;
use Illuminate\Contracts\Encryption\DecryptException;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Support\Facades\Crypt;
use RuntimeException;

/**
 * Enkripsi otomatis riwayat.isi_teks dan riwayat.judul dengan AES-256-GCM.
 *
 * Format ciphertext berversi: "v1:" + base64(nonce 12 byte || tag 16 byte || payload).
 * Prefix versi membuat data ciphertext mudah dikenali, mencegah double encryption,
 * dan memungkinkan data plaintext lama dibaca apa adanya lalu dienkripsi ulang
 * saat baris disimpan kembali (lihat proses migrasi riwayat:encrypt-legacy).
 *
 * Key diturunkan dari config('app.db_encryption_key') memakai SHA-256 (32 byte).
 * Key, plaintext, dan ciphertext tidak pernah ditulis ke log.
 */
class EncryptedOcrText implements Castable, CastsAttributes
{
    /** Prefix format ciphertext versi 1. */
    public const VERSION_PREFIX = 'v1:';

    /** Panjang nonce GCM yang direkomendasikan (byte). */
    private const NONCE_LENGTH = 12;

    /** Panjang authentication tag GCM (byte). */
    private const TAG_LENGTH = 16;

    /**
     * Get the caster class to use when casting from / to this cast target.
     *
     * @param  array<int, string>  $arguments
     * @return CastsAttributes<string|null, string|null>
     */
    public static function castUsing(array $arguments): CastsAttributes
    {
        return new static;
    }

    /**
     * Saat dibaca: dekripsi ciphertext berversi menjadi plaintext.
     *
     * Nilai tanpa prefix versi (data lama) dilewati agar tetap terbaca.
     *
     * @param  array<string, mixed>  $attributes
     * @return string|null
     */
    public function get(Model $model, string $key, mixed $value, array $attributes)
    {
        if (! is_string($value)) {
            return $value;
        }

        if ($this->isEncrypted($value)) {
            return $this->decrypt($value);
        }

        // Data lama isi_teks memakai cast bawaan Laravel 'encrypted'
        // (AES-256-CBC via APP_KEY) sebelum format v1: ada; dekripsi
        // format itu agar riwayat lama tetap terbaca.
        if ($this->isLegacyLaravelEncrypted($value)) {
            return $this->decryptLegacy($value);
        }

        return $value;
    }

    /**
     * Saat disimpan: enkripsi plaintext menjadi ciphertext berversi.
     *
     * Nilai yang sudah berprefix versi dilewati agar tidak diduplikasi.
     *
     * @param  array<string, mixed>  $attributes
     * @return string|null
     */
    public function set(Model $model, string $key, mixed $value, array $attributes)
    {
        if ($value === null) {
            return null;
        }

        $value = (string) $value;

        if ($value === '' || $this->isEncrypted($value)) {
            return $value;
        }

        return $this->encrypt($value);
    }

    /**
     * Enkripsi AES-256-GCM dengan nonce acak dan authentication tag.
     */
    public function encrypt(string $plaintext): string
    {
        $nonce = random_bytes(self::NONCE_LENGTH);
        $tag = '';

        $payload = openssl_encrypt(
            $plaintext,
            'aes-256-gcm',
            $this->derivedKey(),
            OPENSSL_RAW_DATA,
            $nonce,
            $tag,
            '',
            self::TAG_LENGTH,
        );

        if ($payload === false) {
            throw new RuntimeException('Enkripsi AES-256-GCM gagal.');
        }

        return self::VERSION_PREFIX.base64_encode($nonce.$tag.$payload);
    }

    /**
     * Dekripsi ciphertext berversi; gagal bila key salah atau data dirusak.
     */
    public function decrypt(string $ciphertext): string
    {
        if (! $this->isEncrypted($ciphertext)) {
            throw new DecryptException('Format ciphertext riwayat tidak dikenal.');
        }

        $raw = base64_decode(substr($ciphertext, strlen(self::VERSION_PREFIX)), true);

        if ($raw === false || strlen($raw) < self::NONCE_LENGTH + self::TAG_LENGTH) {
            throw new DecryptException('Ciphertext riwayat tidak valid.');
        }

        $nonce = substr($raw, 0, self::NONCE_LENGTH);
        $tag = substr($raw, self::NONCE_LENGTH, self::TAG_LENGTH);
        $payload = substr($raw, self::NONCE_LENGTH + self::TAG_LENGTH);

        $plaintext = openssl_decrypt(
            $payload,
            'aes-256-gcm',
            $this->derivedKey(),
            OPENSSL_RAW_DATA,
            $nonce,
            $tag,
        );

        if ($plaintext === false) {
            throw new DecryptException('Dekripsi ciphertext riwayat gagal.');
        }

        return $plaintext;
    }

    /**
     * Apakah nilai sudah berupa ciphertext berversi (anti double encryption).
     */
    public function isEncrypted(string $value): bool
    {
        return str_starts_with($value, self::VERSION_PREFIX);
    }

    /**
     * Apakah nilai berupa ciphertext format lama cast Laravel 'encrypted':
     * base64 dari JSON berisi iv, value, dan mac.
     */
    public function isLegacyLaravelEncrypted(string $value): bool
    {
        $decoded = base64_decode($value, true);

        if ($decoded === false) {
            return false;
        }

        $payload = json_decode($decoded, true);

        return is_array($payload)
            && isset($payload['iv'], $payload['value'], $payload['mac'])
            && is_string($payload['iv'])
            && is_string($payload['value'])
            && is_string($payload['mac']);
    }

    /**
     * Dekripsi ciphertext format lama Laravel memakai APP_KEY.
     */
    public function decryptLegacy(string $value): string
    {
        return Crypt::decryptString($value);
    }

    /**
     * Turunkan key 32 byte dari konfigurasi memakai SHA-256 biner.
     */
    private function derivedKey(): string
    {
        $key = (string) config('app.db_encryption_key');

        if ($key === '') {
            throw new DecryptException('DB_ENCRYPTION_KEY belum dikonfigurasi.');
        }

        return hash('sha256', $key, true);
    }
}
