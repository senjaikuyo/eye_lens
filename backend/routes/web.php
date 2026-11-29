
<?php

use App\Http\Controllers\AdminAuthController;
use App\Http\Controllers\AdminDashboardController;
use App\Http\Controllers\LogActivityController;
use App\Http\Middleware\EnsureUserIsAdmin;
use Illuminate\Support\Facades\Route;

// Login & Logout Admin
Route::get('/', [AdminAuthController::class, 'showLoginForm'])->name('login');
Route::post('/admin/login', [AdminAuthController::class, 'login'])->name('admin.login.submit');
Route::post('/admin/logout', [AdminAuthController::class, 'logout'])->name('admin.logout');

// Rute Panel Admin Terproteksi
Route::middleware(EnsureUserIsAdmin::class)->prefix('admin')->name('admin.')->group(function () {

    Route::get('/dashboard', [AdminDashboardController::class, 'index'])
        ->name('dashboard');

    Route::get('/logActivity', [LogActivityController::class, 'index'])
        ->name('logActivity');

    Route::get('/feedback', function () {
        return view('Admin.feedbackUser');
    })->name('feedback');

});
