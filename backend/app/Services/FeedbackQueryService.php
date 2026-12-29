<?php

namespace App\Services;

use App\Models\Masukan;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Database\Eloquent\Builder;

class FeedbackQueryService
{
    /**
     * @param  array{search: string, period: string, per_page: int}  $filters
     */
    public function paginate(array $filters): LengthAwarePaginator
    {
        $query = Masukan::query()
            ->with('user:id,email')
            ->latest()
            ->orderByDesc('id');

        if ($filters['period'] === 'today') {
            $query->whereBetween('created_at', $this->todayRange());
        } elseif ($filters['period'] === 'week') {
            $query->whereBetween('created_at', $this->weekRange());
        }

        if ($filters['search'] !== '') {
            $search = $filters['search'];

            $query->where(function (Builder $query) use ($search): void {
                $query->where('pesan', 'like', "%{$search}%")
                    ->orWhereHas('user', function (Builder $userQuery) use ($search): void {
                        $userQuery->where('email', 'like', "%{$search}%");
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
        return [
            'total' => Masukan::query()->count(),
            'today' => Masukan::query()
                ->whereBetween('created_at', $this->todayRange())
                ->count(),
            'this_week' => Masukan::query()
                ->whereBetween('created_at', $this->weekRange())
                ->count(),
        ];
    }

    /**
     * Awal dan akhir hari ini menurut zona tampilan, dalam UTC.
     *
     * @return array{CarbonImmutable, CarbonImmutable}
     */
    private function todayRange(): array
    {
        $now = CarbonImmutable::now(config('eyelens.display_timezone'));

        return [$now->startOfDay()->utc(), $now->endOfDay()->utc()];
    }

    /**
     * Awal dan akhir minggu ini menurut zona tampilan, dalam UTC.
     *
     * @return array{CarbonImmutable, CarbonImmutable}
     */
    private function weekRange(): array
    {
        $now = CarbonImmutable::now(config('eyelens.display_timezone'));

        return [$now->startOfWeek()->utc(), $now->endOfWeek()->utc()];
    }
}
