<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Http\Requests\FeedbackFilterRequest;
use App\Services\FeedbackQueryService;
use Illuminate\Contracts\View\View;

class FeedbackController extends Controller
{
    public function index(
        FeedbackFilterRequest $request,
        FeedbackQueryService $service,
    ): View {
        $filters = $request->filters();
        $statistics = $service->statistics();

        return view('Admin.feedbackUser', [
            'masukans' => $service->paginate($filters),
            'totalFeedback' => $statistics['total'],
            'todayFeedback' => $statistics['today'],
            'weekFeedback' => $statistics['this_week'],
            'search' => $filters['search'],
            'period' => $filters['period'],
        ]);
    }
}
