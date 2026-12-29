<?php

namespace Tests\Feature;

use App\Models\AuditLog;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Carbon;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class AdminLogActivityPageTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        $this->withoutVite();
    }

    public function test_waktu_aktivitas_ditampilkan_dalam_wib(): void
    {
        $this->createLog('2026-12-29 09:55:56');

        $this->actingAs(User::factory()->admin()->create())
            ->get('/admin/logActivity')
            ->assertOk()
            ->assertSee('29/12/2026 16:55:56')
            ->assertDontSee('29/12/2026 09:55:56');
    }

    public function test_aktivitas_hari_ini_mengikuti_tanggal_wib(): void
    {
        // 30 Des 01:00 WIB, padahal di UTC masih 29 Des.
        $this->travelTo(Carbon::parse('2026-12-29 18:00:00', 'UTC'));
        $this->createLog('2026-12-29 16:59:59');
        $hariIni = $this->createLog('2026-12-29 17:00:00');

        $response = $this->actingAs(User::factory()->admin()->create())
            ->get('/admin/logActivity?date_range=today')
            ->assertOk()
            ->assertViewHas('todayActivity', 1);

        $this->assertSame([$hariIni->id], $response->viewData('logs')->pluck('id')->all());
    }

    #[DataProvider('rentangTanggal')]
    public function test_rentang_tanggal_dimulai_tengah_malam_wib(string $rentang, string $sebelumBatas, string $tepatBatas): void
    {
        $this->travelTo(Carbon::parse('2026-12-29 18:00:00', 'UTC'));
        $this->createLog($sebelumBatas);
        $masuk = $this->createLog($tepatBatas);

        $response = $this->actingAs(User::factory()->admin()->create())
            ->get("/admin/logActivity?date_range={$rentang}")
            ->assertOk();

        $this->assertSame([$masuk->id], $response->viewData('logs')->pluck('id')->all());
    }

    /**
     * @return array<string, array{string, string, string}>
     */
    public static function rentangTanggal(): array
    {
        return [
            '7 hari' => ['7days', '2026-12-23 16:59:59', '2026-12-23 17:00:00'],
            '30 hari' => ['30days', '2026-11-30 16:59:59', '2026-11-30 17:00:00'],
        ];
    }

    private function createLog(string $waktuUtc): AuditLog
    {
        return AuditLog::query()->create([
            'audit_id' => (string) Str::uuid(),
            'who' => 'sari@example.com',
            'what' => 'LOGIN',
            'event_time' => Carbon::parse($waktuUtc, 'UTC'),
            'endpoint' => 'api/login',
            'object_name' => 'users',
            'result' => 'SUCCESS',
            'db_user' => 'eyelens',
            'request_id' => (string) Str::uuid(),
        ]);
    }
}
