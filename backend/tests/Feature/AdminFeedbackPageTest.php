<?php

namespace Tests\Feature;

use App\Models\Masukan;
use App\Models\User;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Schema;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class AdminFeedbackPageTest extends TestCase
{
    /**
     * Skema dibuat manual di SQLite in-memory agar tidak bergantung pada
     * migration lama `v_public_users` yang memakai CREATE OR REPLACE VIEW.
     */
    protected function setUp(): void
    {
        parent::setUp();

        Schema::dropIfExists('masukan');
        Schema::dropIfExists('users');

        Schema::create('users', function (Blueprint $table): void {
            $table->id();
            $table->string('email')->unique();
            $table->string('password');
            $table->timestamp('email_verified_at')->nullable();
            $table->rememberToken();
            $table->string('role')->default('user');
            $table->timestamps();
        });

        Schema::create('masukan', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->text('pesan');
            $table->timestamps();
        });

        $this->withoutVite();
    }

    public function test_admin_can_view_feedback_with_statistics(): void
    {
        $author = User::factory()->create(['email' => 'sari@example.com']);
        $this->createFeedback($author, 'Saran mode gelap');
        $this->createFeedback($author, 'Kendala suara');

        $this->actingAs(User::factory()->admin()->create())
            ->get('/admin/feedback')
            ->assertOk()
            ->assertViewIs('Admin.feedbackUser')
            ->assertViewHas('totalFeedback', 2)
            ->assertViewHas('todayFeedback', 2)
            ->assertViewHas('search', '')
            ->assertViewHas('period', 'all')
            ->assertSee('Saran mode gelap')
            ->assertSee('sari@example.com');
    }

    public function test_feedback_page_filters_by_search(): void
    {
        $author = User::factory()->create(['email' => 'sari@example.com']);
        $otherAuthor = User::factory()->create(['email' => 'other@example.com']);
        $this->createFeedback($author, 'Saran mode gelap');
        $this->createFeedback($otherAuthor, 'Kendala suara');

        $this->actingAs(User::factory()->admin()->create())
            ->get('/admin/feedback?search=sari@example.com')
            ->assertOk()
            ->assertViewHas('search', 'sari@example.com')
            ->assertSee('Saran mode gelap')
            ->assertSee('sari@example.com')
            ->assertDontSee('Sari')
            ->assertDontSee('Kendala suara');
    }

    public function test_feedback_page_paginates_results(): void
    {
        $author = User::factory()->create();

        foreach (range(1, 12) as $number) {
            $this->createFeedback($author, "Masukan ke-$number");
        }

        $this->actingAs(User::factory()->admin()->create())
            ->get('/admin/feedback?page=2')
            ->assertOk()
            ->assertSee('11 - 12')
            ->assertSee('Masukan ke-2');
    }

    public function test_feedback_page_redirects_non_admin(): void
    {
        $this->actingAs(User::factory()->create())
            ->get('/admin/feedback')
            ->assertRedirect(route('login'));
    }

    public function test_waktu_masukan_ditampilkan_dalam_wib(): void
    {
        $this->travelTo(Carbon::parse('2026-12-29 09:55:00', 'UTC'));
        $this->createFeedback(User::factory()->create(), 'Saran mode gelap');

        $this->actingAs(User::factory()->admin()->create())
            ->get('/admin/feedback')
            ->assertOk()
            ->assertSee('29 Dec 2026, 16:55');
    }

    #[DataProvider('periodeMasukan')]
    public function test_periode_masukan_dimulai_tengah_malam_wib(string $periode, string $sebelumBatas, string $tepatBatas): void
    {
        $author = User::factory()->create();
        $this->travelTo(Carbon::parse($sebelumBatas, 'UTC'));
        $this->createFeedback($author, 'Masukan lama');
        $this->travelTo(Carbon::parse($tepatBatas, 'UTC'));
        $this->createFeedback($author, 'Masukan baru');
        // 30 Des 01:00 WIB, padahal di UTC masih 29 Des.
        $this->travelTo(Carbon::parse('2026-12-29 18:00:00', 'UTC'));

        $this->actingAs(User::factory()->admin()->create())
            ->get("/admin/feedback?period={$periode}")
            ->assertOk()
            ->assertViewHas($periode === 'today' ? 'todayFeedback' : 'weekFeedback', 1)
            ->assertSee('Masukan baru')
            ->assertDontSee('Masukan lama');
    }

    /**
     * @return array<string, array{string, string, string}>
     */
    public static function periodeMasukan(): array
    {
        return [
            'hari ini' => ['today', '2026-12-29 16:59:59', '2026-12-29 17:00:00'],
            'minggu ini' => ['week', '2026-12-27 16:59:59', '2026-12-27 17:00:00'],
        ];
    }

    private function createFeedback(User $author, string $pesan): Masukan
    {
        return Masukan::query()->create([
            'user_id' => $author->id,
            'pesan' => $pesan,
        ]);
    }
}
