<?php

namespace Database\Seeders;

use App\Models\User;
use Illuminate\Database\Console\Seeds\WithoutModelEvents;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;

class DatabaseSeeder extends Seeder
{
    use WithoutModelEvents;

    /**
     * Seed the application's database.
     */
    public function run(): void
    {
        $password = (string) config('eyelens.admin.password');

        if ($password === '') {
            $this->command?->warn('ADMIN_PASSWORD kosong, akun admin tidak dibuat.');

            return;
        }

        User::updateOrCreate(
            ['email' => (string) config('eyelens.admin.email')],
            [
                'password' => Hash::make($password),
                'role' => 'admin',
            ]
        );
    }
}
