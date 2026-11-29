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
            ->distinct('user_id')
            ->count('user_id');

        $todayActivity = AuditLog::whereDate(
            'timestamp',
            today()
        )->count();

        // Query utama
        $query = AuditLog::with('user');

        // Search
        if ($request->filled('search')) {
            $search = $request->search;

            $query->where(function ($q) use ($search) {
                $q->where('aktor', 'like', "%{$search}%")
                    ->orWhere('aksi', 'like', "%{$search}%")
                    ->orWhere('objek', 'like', "%{$search}%")
                    ->orWhere('keterangan', 'like', "%{$search}%");
            });
        }

        // Filter aktivitas
        if (in_array($request->activity, ['login', 'logout'])) {
            $query->where('aksi', $request->activity);
        }

        // Filter rentang tanggal
        if ($request->date_range === 'today') {
            $query->whereDate('timestamp', today());
        } elseif ($request->date_range === '7days') {
            $query->where(
                'timestamp',
                '>=',
                now()->subDays(6)->startOfDay()
            );
        } elseif ($request->date_range === '30days') {
            $query->where(
                'timestamp',
                '>=',
                now()->subDays(29)->startOfDay()
            );
        }

        // Ambil data terbaru
        $logs = $query
            ->orderByDesc('timestamp')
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
