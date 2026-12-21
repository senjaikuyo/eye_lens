<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;
use App\Models\Masukan;

class AdminDashboardController extends Controller
{
    public function index()
    {
        $totalActivity = AuditLog::count();

        $todayActivity = AuditLog::whereDate(
            'event_time',
            today()
        )->count();

        $recentLogs = AuditLog::orderByDesc('event_time')
            ->take(3)
            ->get();

        $totalFeedback = Masukan::count();
        $recentFeedbacks = Masukan::with('user:id,email')
            ->orderByDesc('created_at')
            ->take(3)
            ->get();

        return view('Admin.dashboardAdmin', compact(
            'totalActivity',
            'todayActivity',
            'recentLogs',
            'totalFeedback',
            'recentFeedbacks'
        ));
    }
}
