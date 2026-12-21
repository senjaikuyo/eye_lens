<?php

namespace Tests\Feature;

use App\Models\Masukan;
use App\Models\User;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class MasukanControllerTest extends TestCase
{
    /**
     * Skema dibuat manual di SQLite in-memory agar tidak bergantung pada
     * migration lama `v_public_users` yang memakai CREATE OR REPLACE VIEW
     * (tidak didukung SQLite).
     */
    protected function setUp(): void
    {
        parent::setUp();

        Schema::dropIfExists('audit_log');
        Schema::dropIfExists('masukan');
        Schema::dropIfExists('users');

        Schema::create('users', function (Blueprint $table) {
            $table->id();
            $table->string('email')->unique();
            $table->string('password');
            $table->timestamp('email_verified_at')->nullable();
            $table->rememberToken();
            $table->string('role')->default('user');
            $table->timestamps();
        });

        Schema::create('masukan', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->text('pesan');
            $table->timestamps();
        });

        Schema::create('audit_log', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->nullable();
            $table->string('audit_id', 50)->nullable();
            $table->string('who', 100)->nullable();
            $table->string('what', 100)->nullable();
            $table->dateTime('event_time')->nullable();
            $table->string('endpoint', 255)->nullable();
            $table->string('object_name', 255)->nullable();
            $table->string('result', 20)->default('SUCCESS');
            $table->string('db_user', 100)->nullable();
            $table->string('request_id', 100)->nullable();
        });
    }

    public function test_feedback_requires_authentication(): void
    {
        $this->postJson('/api/masukan', ['pesan' => 'Saran'])
            ->assertStatus(401);

        $this->assertDatabaseCount('masukan', 0);
    }

    public function test_feedback_is_stored_for_authenticated_user(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $this->postJson('/api/masukan', ['pesan' => '  Tolong tambah mode gelap  '])
            ->assertStatus(201)
            ->assertJsonPath('status', 'success')
            ->assertJsonPath('masukan.pesan', 'Tolong tambah mode gelap');

        $this->assertDatabaseHas('masukan', [
            'user_id' => $user->id,
            'pesan' => 'Tolong tambah mode gelap',
        ]);

        $this->assertDatabaseHas('audit_log', [
            'user_id' => $user->id,
            'what' => 'KIRIM_MASUKAN',
            'result' => 'SUCCESS',
        ]);
    }

    public function test_user_id_from_payload_is_ignored(): void
    {
        $authenticated = User::factory()->create();
        $other = User::factory()->create();
        Sanctum::actingAs($authenticated);

        $this->postJson('/api/masukan', [
            'pesan' => 'Saran',
            'user_id' => $other->id,
        ])->assertStatus(201);

        $this->assertDatabaseHas('masukan', [
            'user_id' => $authenticated->id,
        ]);
        $this->assertDatabaseMissing('masukan', [
            'user_id' => $other->id,
        ]);
    }

    public function test_empty_or_whitespace_feedback_is_rejected(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $this->postJson('/api/masukan', ['pesan' => '   '])
            ->assertStatus(422)
            ->assertJsonValidationErrors('pesan');

        $this->assertDatabaseCount('masukan', 0);
    }

    public function test_feedback_longer_than_limit_is_rejected(): void
    {
        $user = User::factory()->create();
        Sanctum::actingAs($user);

        $this->postJson('/api/masukan', [
            'pesan' => str_repeat('a', 5001),
        ])
            ->assertStatus(422)
            ->assertJsonValidationErrors('pesan');

        $this->assertDatabaseCount('masukan', 0);
    }

    public function test_feedback_list_requires_authentication(): void
    {
        $this->getJson('/api/admin/masukan')->assertStatus(401);
    }

    public function test_feedback_list_is_forbidden_for_non_admin(): void
    {
        Sanctum::actingAs(User::factory()->create());

        $this->getJson('/api/admin/masukan')->assertStatus(403);
    }

    public function test_admin_can_list_feedback_with_statistics_and_meta(): void
    {
        $author = User::factory()->create(['email' => 'budi@example.com']);

        Masukan::query()->create([
            'user_id' => $author->id,
            'pesan' => 'Mode gelap sangat membantu',
        ]);

        Sanctum::actingAs(User::factory()->admin()->create());

        $this->getJson('/api/admin/masukan')
            ->assertOk()
            ->assertJsonPath('status', 'success')
            ->assertJsonPath('stats.total', 1)
            ->assertJsonPath('stats.today', 1)
            ->assertJsonPath('data.0.pesan', 'Mode gelap sangat membantu')
            ->assertJsonPath('data.0.user.email', 'budi@example.com')
            ->assertJsonMissingPath('data.0.user.name')
            ->assertJsonPath('meta.per_page', 10)
            ->assertJsonPath('meta.total', 1);
    }

    public function test_feedback_list_filters_by_search_and_period(): void
    {
        $author = User::factory()->create();

        Masukan::query()->create([
            'user_id' => $author->id,
            'pesan' => 'Saran mode gelap',
        ]);

        $oldFeedback = new Masukan([
            'user_id' => $author->id,
            'pesan' => 'Kendala lama',
        ]);
        $oldFeedback->created_at = now()->subDays(3);
        $oldFeedback->save();

        Sanctum::actingAs(User::factory()->admin()->create());

        $this->getJson('/api/admin/masukan?search=gelap')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.pesan', 'Saran mode gelap');

        $this->getJson('/api/admin/masukan?period=today')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.pesan', 'Saran mode gelap');
    }

    public function test_feedback_list_rejects_invalid_filters(): void
    {
        Sanctum::actingAs(User::factory()->admin()->create());

        $this->getJson('/api/admin/masukan?period=bulan')
            ->assertStatus(422)
            ->assertJsonValidationErrors('period');

        $this->getJson('/api/admin/masukan?per_page=101')
            ->assertStatus(422)
            ->assertJsonValidationErrors('per_page');
    }
}
