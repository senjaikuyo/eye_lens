<?php

use App\Http\Controllers\Api\MasukanController;
use App\Http\Controllers\Api\PengaturanController;
use App\Http\Controllers\Api\SyncController;
use App\Http\Controllers\ChangePasswordController;
use App\Http\Controllers\UsersController;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;

// Rute Publik (Autentikasi & Reset Password)
Route::post('/register', [UsersController::class, 'register']);
Route::post('/login', [UsersController::class, 'login']);

// Password Reset Routes
Route::post('/forgot-password', [ChangePasswordController::class, 'sendResetCode'])
    ->middleware('throttle:10,1');
Route::post('/verify-reset-code', [ChangePasswordController::class, 'verifyResetCode'])
    ->middleware('throttle:10,1');
Route::post('/reset-password', [ChangePasswordController::class, 'resetPassword'])
    ->middleware('throttle:10,1');

// Rute Terproteksi Sanctum
Route::middleware('auth:sanctum')->group(function () {
    Route::post('/logout', [UsersController::class, 'logout']);
    Route::get('/me', [UsersController::class, 'getProfile']);
    Route::get('/profile', [UsersController::class, 'getProfile']);
    Route::post('/change-password', [ChangePasswordController::class, 'changePassword']);

    // Route Sinkronisasi
    Route::post('/sync', [SyncController::class, 'sync']);

    // Pengaturan dan masukan
    Route::put('/pengaturan', [PengaturanController::class, 'update']);
    Route::post('/masukan', [MasukanController::class, 'store']);

    // Rute Admin Masukan (SKPL-F018)
    Route::get('/admin/masukan', function (Request $request) {
        $user = $request->user();
        $isAdmin = method_exists($user, 'isAdmin')
            ? $user->isAdmin()
            : (($user->role ?? null) === 'admin');

        if (! $isAdmin) {
            return response()->json([
                'status' => 'error',
                'message' => 'Akses ditolak. Khusus administrator.',
            ], 403);
        }

        return app(MasukanController::class)->index($request);
    });
});