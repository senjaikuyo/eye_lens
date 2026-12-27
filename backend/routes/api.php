<?php

use App\Http\Controllers\Api\MasukanController;
use App\Http\Controllers\Api\PengaturanController;
use App\Http\Controllers\Api\RiwayatController;
use App\Http\Controllers\Api\SyncController;
use App\Http\Controllers\ChangePasswordController;
use App\Http\Controllers\UsersController;
use App\Http\Controllers\Api\Online\OcrController;
use Illuminate\Support\Facades\Route;

// Rute Publik (Registrasi OTP, Autentikasi & Reset Password)
Route::post('/register/send-otp', [UsersController::class, 'sendRegisterOtp'])
    ->middleware('throttle:10,1,register-send-otp');
Route::post('/register/verify-otp', [UsersController::class, 'verifyRegisterOtp'])
    ->middleware('throttle:10,1,register-verify-otp');
Route::post('/register', [UsersController::class, 'register'])
    ->middleware('throttle:10,1,register');
Route::post('/login', [UsersController::class, 'login'])
    ->middleware('throttle:10,1,login');

// Password Reset Routes
Route::post('/forgot-password/send-otp', [ChangePasswordController::class, 'sendResetCode'])
    ->middleware('throttle:10,1,forgot-password-send-otp');
Route::post('/forgot-password/verify', [ChangePasswordController::class, 'verifyResetCode'])
    ->middleware('throttle:10,1,forgot-password-verify');
Route::post('/forgot-password/reset', [ChangePasswordController::class, 'resetPassword'])
    ->middleware('throttle:10,1,forgot-password-reset');

// Rute Terproteksi Sanctum
Route::middleware('auth:sanctum')->group(function () {
    Route::post('/logout', [UsersController::class, 'logout']);
    Route::get('/me', [UsersController::class, 'getProfile']);
    Route::put('/change-password', [ChangePasswordController::class, 'changePassword'])
        ->middleware('throttle:10,1,change-password');

    // Route Sinkronisasi
    Route::post('/sync', [SyncController::class, 'sync']);

    // Riwayat teks milik sendiri: unduh di perangkat lain dan hapus.
    Route::middleware('throttle:60,1,riwayat')->group(function () {
        Route::get('/riwayat', [RiwayatController::class, 'index']);
        Route::delete('/riwayat', [RiwayatController::class, 'destroyAll']);
        Route::delete('/riwayat/{clientUuid}', [RiwayatController::class, 'destroy']);
    });

    // Pengaturan dan masukan
    Route::put('/pengaturan', [PengaturanController::class, 'update']);
    Route::post('/masukan', [MasukanController::class, 'store']);

    // Rute Admin Masukan (SKPL-F018)
    Route::get('/admin/masukan', [MasukanController::class, 'index']);

    // Rute OCR Online
    Route::post('/ocr/online', [OcrController::class, 'recognize'])
    ->middleware('throttle:10,1,ocr-online');
});