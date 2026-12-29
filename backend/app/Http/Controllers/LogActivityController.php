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

        // Batas hari mengikuti zona tampilan, lalu diubah ke UTC sesuai isi database.
        $startOfToday = now(config('eyelens.display_timezone'))->toImmutable()->startOfDay();
        $today = [$startOfToday->utc(), $startOfToday->endOfDay()->utc()];

        $todayActivity = AuditLog::whereBetween('event_time', $today)->count();

        // Query utama
        $query = AuditLog::query();

        // Pencarian (pastikan berupa string agar ?search[]=foo tidak memicu 500)
        $search = $request->query('search');
        if (is_string($search) && trim($search) !== '') {
            $search = trim($search);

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
        $activity = $request->query('activity');
        if (is_string($activity) && $activity !== '') {
            $query->where('what', $activity);
        }

        // Filter hasil aktivitas
        $resultFilter = $request->query('result');
        if (is_string($resultFilter) && $resultFilter !== '') {
            $query->where('result', $resultFilter);
        }

        // Filter rentang tanggal
        $dateRange = $request->query('date_range');
        if ($dateRange === 'today') {
            $query->whereBetween('event_time', $today);
        } elseif ($dateRange === '7days') {
            $query->where('event_time', '>=', $startOfToday->subDays(6)->utc());
        } elseif ($dateRange === '30days') {
            $query->where('event_time', '>=', $startOfToday->subDays(29)->utc());
        }

        $activityOptions = AuditLog::query()
            ->whereNotNull('what')
            ->where('what', '!=', '')
            ->distinct()
            ->orderBy('what')
            ->pluck('what');

        // Data terbaru
        $logs = $query
            ->orderByDesc('event_time')
            ->paginate(10)
            ->withQueryString();

        return view('Admin.logActivity', compact(
            'logs',
            'totalActivity',
            'totalUser',
            'todayActivity',
            'activityOptions'
        ));
    }
}
