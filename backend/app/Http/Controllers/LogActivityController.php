<?php

namespace App\Http\Controllers;

use App\Models\AuditLog;
use Illuminate\Http\Request;

class LogActivityController extends Controller
{
    public function index(Request $request)
    {
        // Statistik
        $totalActivity = AuditLog::count();

        $totalUser = AuditLog::whereNotNull('user_id')
            ->distinct()
            ->count('user_id');

        $todayActivity = AuditLog::whereDate(
            'event_time',
            today()
        )->count();

        // Query utama
        $query = AuditLog::with('user');

        // Pencarian
        if ($request->filled('search')) {
            $search = $request->search;

            $query->where(function ($q) use ($search) {
                $q->where('audit_id', 'like', "%{$search}%")
                    ->orWhere('who', 'like', "%{$search}%")
                    ->orWhere('what', 'like', "%{$search}%")
                    ->orWhere('endpoint', 'like', "%{$search}%")
                    ->orWhere('object_name', 'like', "%{$search}%")
                    ->orWhere('result', 'like', "%{$search}%")
                    ->orWhere('db_user', 'like', "%{$search}%")
                    ->orWhere('request_id', 'like', "%{$search}%");
            });
        }

        // Filter aktivitas
        if ($request->filled('activity')) {
            $query->where('what', $request->activity);
        }

        // Filter hasil aktivitas
        if ($request->filled('result')) {
            $query->where('result', $request->result);
        }

        // Filter rentang tanggal
        if ($request->date_range === 'today') {
            $query->whereDate('event_time', today());
        } elseif ($request->date_range === '7days') {
            $query->where(
                'event_time',
                '>=',
                now()->subDays(6)->startOfDay()
            );
        } elseif ($request->date_range === '30days') {
            $query->where(
                'event_time',
                '>=',
                now()->subDays(29)->startOfDay()
            );
        }

        // Data terbaru
        $logs = $query
            ->orderByDesc('event_time')
            ->paginate(10)
            ->withQueryString();

        return view('Admin.logActivity', compact(
            'logs',
            'totalActivity',
            'totalUser',
            'todayActivity'
        ));
    }
}
