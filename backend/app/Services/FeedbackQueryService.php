<?php

namespace App\Services;

use App\Models\Masukan;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Carbon;

class FeedbackQueryService
{
    /**
     * @param  array{search: string, period: string, per_page: int}  $filters
     */
    public function paginate(array $filters): LengthAwarePaginator
    {
        $query = Masukan::query()
            ->with('user:id,name,email')
            ->latest()
            ->orderByDesc('id');

        if ($filters['period'] === 'today') {
            $query->whereDate('created_at', Carbon::today()->toDateString());
        } elseif ($filters['period'] === 'week') {
            $query->whereBetween('created_at', [
                Carbon::now()->startOfWeek(),
                Carbon::now()->endOfWeek(),
            ]);
        }

        if ($filters['search'] !== '') {
            $search = $filters['search'];

            $query->where(function (Builder $query) use ($search): void {
                $query->where('pesan', 'like', "%{$search}%")
                    ->orWhereHas('user', function (Builder $userQuery) use ($search): void {
                        $userQuery->where('name', 'like', "%{$search}%")
                            ->orWhere('email', 'like', "%{$search}%");
                    });
            });
        }

        return $query->paginate($filters['per_page'])->appends($filters);
    }

    /**
     * @return array{total: int, today: int, this_week: int}
     */
    public function statistics(): array
    {
        $now = Carbon::now();

        return [
            'total' => Masukan::query()->count(),
            'today' => Masukan::query()
                ->whereDate('created_at', $now->toDateString())
                ->count(),
            'this_week' => Masukan::query()
                ->whereBetween('created_at', [
                    $now->copy()->startOfWeek(),
                    $now->copy()->endOfWeek(),
                ])
                ->count(),
        ];
    }
}
