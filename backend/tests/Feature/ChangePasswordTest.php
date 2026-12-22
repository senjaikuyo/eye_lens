<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class ChangePasswordTest extends TestCase
{
    use RefreshDatabase;

    public function test_returns_401_when_no_token_is_provided(): void
    {
        $response = $this->putJson('/api/change-password', [
            'current_password' => 'OldPassword123!',
            'password' => 'NewPassword2026@!',
            'password_confirmation' => 'NewPassword2026@!',
        ]);

        $response->assertStatus(401);
    }

    public function test_valid_payload_updates_password_writes_audit_log_and_returns_200(): void
    {
        $user = User::factory()->create([
            'password' => Hash::make('OldPassword123!'),
        ]);

        Sanctum::actingAs($user);

        $response = $this->putJson('/api/change-password', [
            'current_password' => 'OldPassword123!',
            'password' => 'NewPassword2026@!',
            'password_confirmation' => 'NewPassword2026@!',
        ]);

        $response->assertStatus(200)
            ->assertJson(['message' => 'Kata sandi berhasil diperbarui.']);

        $user->refresh();

        $this->assertTrue(Hash::check('NewPassword2026@!', $user->password));
        $this->assertFalse(Hash::check('OldPassword123!', $user->password));

        $this->assertDatabaseHas('audit_log', [
            'user_id' => $user->id,
            'who' => $user->email,
            'what' => 'CHANGE_PASSWORD',
            'object_name' => 'users',
            'result' => 'SUCCESS',
        ]);
    }

    public function test_rejects_wrong_current_password_without_changing_state(): void
    {
        $user = User::factory()->create([
            'password' => Hash::make('OldPassword123!'),
        ]);

        Sanctum::actingAs($user);

        $response = $this->putJson('/api/change-password', [
            'current_password' => 'WrongPassword123!',
            'password' => 'NewPassword2026@!',
            'password_confirmation' => 'NewPassword2026@!',
        ]);

        $response->assertStatus(422)
            ->assertJsonValidationErrors([
                'current_password' => 'Kata sandi saat ini tidak cocok.',
            ]);

        $user->refresh();

        $this->assertTrue(Hash::check('OldPassword123!', $user->password));
        $this->assertDatabaseMissing('audit_log', ['what' => 'CHANGE_PASSWORD']);
    }

    public function test_rejects_new_password_same_as_current(): void
    {
        $user = User::factory()->create([
            'password' => Hash::make('OldPassword123!'),
        ]);

        Sanctum::actingAs($user);

        $response = $this->putJson('/api/change-password', [
            'current_password' => 'OldPassword123!',
            'password' => 'OldPassword123!',
            'password_confirmation' => 'OldPassword123!',
        ]);

        $response->assertStatus(422)
            ->assertJsonValidationErrors([
                'password' => 'Kata sandi baru tidak boleh sama dengan kata sandi saat ini.',
            ]);

        $this->assertDatabaseMissing('audit_log', ['what' => 'CHANGE_PASSWORD']);
    }

    public function test_rejects_weak_new_password(): void
    {
        $user = User::factory()->create([
            'password' => Hash::make('OldPassword123!'),
        ]);

        Sanctum::actingAs($user);

        $response = $this->putJson('/api/change-password', [
            'current_password' => 'OldPassword123!',
            'password' => 'lemah',
            'password_confirmation' => 'lemah',
        ]);

        $response->assertStatus(422)
            ->assertJsonValidationErrors(['password']);

        $this->assertDatabaseMissing('audit_log', ['what' => 'CHANGE_PASSWORD']);
    }

    public function test_post_method_is_not_allowed_for_change_password(): void
    {
        $user = User::factory()->create([
            'password' => Hash::make('OldPassword123!'),
        ]);

        Sanctum::actingAs($user);

        $this->postJson('/api/change-password', [
            'current_password' => 'OldPassword123!',
            'password' => 'NewPassword2026@!',
            'password_confirmation' => 'NewPassword2026@!',
        ])->assertStatus(405);
    }
}
