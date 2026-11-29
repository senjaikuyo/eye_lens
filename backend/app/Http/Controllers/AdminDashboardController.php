<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;

class AdminDashboardController extends Controller
{
    public function index()
    {
        $totalActivity = AuditLog::count();

        $todayActivity = AuditLog::whereDate(
            'timestamp',
            today()
        )->count();

        $recentLogs = AuditLog::orderByDesc('timestamp')
            ->take(3)
            ->get();

        return view('Admin.dashboardAdmin', compact(
            'totalActivity',
            'todayActivity',
            'recentLogs'
        ));
    }
}