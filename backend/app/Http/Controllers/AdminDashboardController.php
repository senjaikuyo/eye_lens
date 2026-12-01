<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;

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

        return view('Admin.dashboardAdmin', compact(
            'totalActivity',
            'todayActivity',
            'recentLogs'
        ));
    }
}
