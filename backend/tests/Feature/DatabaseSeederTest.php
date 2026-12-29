<?php

namespace Tests\Feature;

use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class DatabaseSeederTest extends TestCase
{
    use RefreshDatabase;

    public function test_seeder_creates_no_admin_when_admin_password_is_empty(): void
    {
        config(['eyelens.admin.password' => null]);

        $this->seed(DatabaseSeeder::class);

        $this->assertDatabaseCount('users', 0);
    }

    public function test_seeder_creates_admin_with_configured_password(): void
    {
        config([
            'eyelens.admin.email' => 'admin@example.com',
            'eyelens.admin.password' => 'Sandi-Uji-123',
        ]);

        $this->seed(DatabaseSeeder::class);

        $admin = User::where('email', 'admin@example.com')->sole();

        $this->assertSame('admin', $admin->role);
        $this->assertTrue(Hash::check('Sandi-Uji-123', $admin->password));
    }
}
