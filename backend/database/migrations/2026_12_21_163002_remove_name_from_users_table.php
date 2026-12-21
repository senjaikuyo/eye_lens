<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     */
    public function up(): void
    {
        if (! Schema::hasColumn('users', 'name')) {
            return;
        }

        if (DB::getDriverName() === 'sqlite') {
            DB::statement('DROP VIEW IF EXISTS v_public_users');
        } else {
            DB::statement('CREATE OR REPLACE VIEW v_public_users AS SELECT id, email, created_at FROM users');
        }

        Schema::table('users', function (Blueprint $table): void {
            $table->dropColumn('name');
        });

        if (DB::getDriverName() === 'sqlite') {
            DB::statement('CREATE VIEW v_public_users AS SELECT id, email, created_at FROM users');
        }
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        if (Schema::hasColumn('users', 'name')) {
            return;
        }

        Schema::table('users', function (Blueprint $table): void {
            $table->string('name')->default('');
        });

        if (DB::getDriverName() === 'sqlite') {
            DB::statement('DROP VIEW IF EXISTS v_public_users');
            DB::statement('CREATE VIEW v_public_users AS SELECT id, name, email, created_at FROM users');

            return;
        }

        DB::statement('CREATE OR REPLACE VIEW v_public_users AS SELECT id, name, email, created_at FROM users');
    }
};
