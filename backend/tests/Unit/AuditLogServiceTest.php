<?php

namespace Tests\Unit;

use App\Models\AuditLog;
use App\Services\AuditLogService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Request;
use Tests\TestCase;

class AuditLogServiceTest extends TestCase
{
    use RefreshDatabase;

    public function test_aktivitas_tanpa_user_dicatat_sebagai_unknown(): void
    {
        (new AuditLogService)->logActivity(Request::create('/api/login', 'POST'), null, 'USER_LOGIN_FAILED', 'users', 'FAILED');

        $log = AuditLog::query()->first();

        $this->assertDatabaseCount('audit_log', 1);
        $this->assertNotNull($log);
        $this->assertEquals('unknown', $log->who);
        $this->assertNull($log->user_id);
    }
}