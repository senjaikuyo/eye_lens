<?php

use App\Http\Controllers\Admin\FeedbackController;
use App\Http\Controllers\AdminAuthController;
use App\Http\Controllers\AdminDashboardController;
use App\Http\Controllers\LogActivityController;
use App\Http\Middleware\EnsureUserIsAdmin;
use Illuminate\Support\Facades\Route;

// Login & Logout Admin
Route::get('/', [AdminAuthController::class, 'showLoginForm'])
    ->name('login');

Route::post('/admin/login', [AdminAuthController::class, 'login'])
    ->middleware('throttle:10,1,admin-login')
    ->name('admin.login.submit');

Route::post('/admin/logout', [AdminAuthController::class, 'logout'])
    ->name('admin.logout');

// Panel Admin
Route::middleware(EnsureUserIsAdmin::class)
    ->prefix('admin')
    ->name('admin.')
    ->group(function () {

        Route::get('/dashboard', [AdminDashboardController::class, 'index'])
            ->name('dashboard');

        // URL dipertahankan /logActivity agar tautan dashboard dan penanda
        // lama tetap berfungsi, tetapi datanya kini berasal dari controller.
        Route::get('/logActivity', [LogActivityController::class, 'index'])
            ->name('logActivity');

        // Masukan memakai controller dari main agar filter dan datanya utuh.
        Route::get('/feedback', [FeedbackController::class, 'index'])
            ->name('feedback');

    });
