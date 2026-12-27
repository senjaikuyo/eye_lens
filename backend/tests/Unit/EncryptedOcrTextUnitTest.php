<?php

namespace Tests\Unit;

use App\Models\Casts\EncryptedOcrText;
use Tests\TestCase;

class EncryptedOcrTextUnitTest extends TestCase
{
    public function test_teks_terenkripsi_dan_bisa_didekripsi(): void
    {
        $cast = new EncryptedOcrText;
        $hasil = $cast->encrypt('halo dunia');

        $this->assertTrue($cast->isEncrypted($hasil));
        $this->assertEquals('halo dunia', $cast->decrypt($hasil));
    }

    public function test_teks_biasa_bukan_ciphertext(): void
    {
        $cast = new EncryptedOcrText;

        $this->assertFalse($cast->isEncrypted('halo dunia'));
        $this->assertFalse($cast->isLegacyLaravelEncrypted('halo dunia'));
    }
}