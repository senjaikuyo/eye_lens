<?php

use App\Http\Controllers\AdminAuthController;
use App\Http\Middleware\EnsureUserIsAdmin;
use App\Models\Masukan;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Route;

// Login & Logout Admin
Route::get('/', [AdminAuthController::class, 'showLoginForm'])->name('login');
Route::post('/admin/login', [AdminAuthController::class, 'login'])->name('admin.login.submit');
Route::post('/admin/logout', [AdminAuthController::class, 'logout'])->name('admin.logout');

// Rute Panel Admin Terproteksi
Route::middleware(EnsureUserIsAdmin::class)->prefix('admin')->name('admin.')->group(function () {
    Route::get('/dashboard', function () {
        return view('Admin.dashboardAdmin');
    })->name('dashboard');

    Route::get('/logActivity', function () {
        return view('Admin.logActivity');
    })->name('logActivity');

    Route::get('/feedback', function (Request $request) {
        $search = trim((string) $request->query('search', ''));
        $period = $request->query('period', 'all');
        if (! in_array($period, ['all', 'today', 'week'], true)) {
            $period = 'all';
        }

        $now = now();
        $totalFeedback = Masukan::query()->count();
        $todayFeedback = Masukan::query()->whereDate('created_at', $now->toDateString())->count();
        $weekFeedback = Masukan::query()
            ->whereBetween('created_at', [
                $now->copy()->startOfWeek(),
                $now->copy()->endOfWeek(),
            ])
            ->count();

        $query = Masukan::query()
            ->with(['user:id,name,email'])
            ->latest();

        if ($period === 'today') {
            $query->whereDate('created_at', $now->toDateString());
        } elseif ($period === 'week') {
            $query->whereBetween('created_at', [
                $now->copy()->startOfWeek(),
                $now->copy()->endOfWeek(),
            ]);
        }

        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('pesan', 'like', '%' . $search . '%')
                    ->orWhereHas('user', function ($userQuery) use ($search) {
                        $userQuery->where('name', 'like', '%' . $search . '%')
                            ->orWhere('email', 'like', '%' . $search . '%');
                    });
            });
        }

        $masukans = $query->paginate(10)->appends($request->query());

        return view('Admin.feedbackUser', [
            'masukans' => $masukans,
            'totalFeedback' => $totalFeedback,
            'todayFeedback' => $todayFeedback,
            'weekFeedback' => $weekFeedback,
            'search' => $search,
            'period' => $period,
        ]);
    })->name('feedback');
});