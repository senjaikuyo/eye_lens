<?php

namespace App\Models;

use App\Models\Casts\EncryptedOcrText;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Riwayat extends Model
{
    use HasFactory;

    protected $table = 'riwayat';

    protected $fillable = [
        'user_id',
        'judul',
        'isi_teks',
        'jumlah_kata',
        'sumber',
        'waktu',
    ];

    /**
     * Get the attributes that should be cast.
     *
     * judul dan isi_teks dienkripsi otomatis dengan AES-256-GCM (format
     * berversi "v1:"). Plaintext lama tanpa prefix tetap terbaca; saat
     * disimpan kembali akan ikut dienkripsi sehingga migrasi data lama
     * bersifat bertahap dan aman.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'judul' => EncryptedOcrText::class,
            'isi_teks' => EncryptedOcrText::class,
            'waktu' => 'datetime',
            'jumlah_kata' => 'integer',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
