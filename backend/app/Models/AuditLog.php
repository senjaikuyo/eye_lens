<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class AuditLog extends Model
{
    use HasFactory;

    protected $table = 'audit_log';

    public $timestamps = false;

    protected $primaryKey = 'id';

    protected $fillable = [
        'audit_id',
        'user_id',
        'who',
        'what',
        'event_time',
        'endpoint',
        'object_name',
        'result',
        'db_user',
        'request_id',

        // Kolom tambahan dari struktur lama
        'aktor',
        'aksi',
        'objek',
        'ip',
        'user_agent',
        'keterangan',
        'timestamp',
    ];

    protected function casts(): array
    {
        return [
            'event_time' => 'datetime',
            'timestamp' => 'datetime',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class);
    }
}
