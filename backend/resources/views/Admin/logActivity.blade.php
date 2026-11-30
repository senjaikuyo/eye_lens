
<!DOCTYPE html>
<html lang="en">

<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">

    <title>Log Activity | EyeLens</title>
    <link rel="icon" type="image/png" href="{{ asset('images/logo.png') }}">

    @vite([
        'resources/css/admin/sidebar.css',
        'resources/css/admin/logActivity.css'
    ])

    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>

    <link href="https://fonts.googleapis.com/css2?family=Poppins:wght@400;500;600;700&display=swap"
        rel="stylesheet">

    <script src="https://unpkg.com/lucide@latest"></script>
</head>

<body>

    {{-- Sidebar --}}
    @include('components.sidebar')

    {{-- Main Content --}}
    <main class="main-content" id="mainContent">

        {{-- Header --}}
        <header class="page-header">
            <h1>Audit Log</h1>
            <p>Monitor and review system activity records</p>
        </header>

        {{-- Statistics --}}
        <section class="statistics">

            <div class="stat-card">
                <div class="stat-title">
                    <div class="stat-icon">
                        <i data-lucide="activity"></i>
                    </div>
                    <span>Total Aktivitas</span>
                </div>
                <h2>{{ number_format($totalActivity) }}</h2>
            </div>

            <div class="stat-card">
                <div class="stat-title">
                    <div class="stat-icon">
                        <i data-lucide="users"></i>
                    </div>
                    <span>Total Pengguna</span>
                </div>
                <h2>{{ number_format($totalUser) }}</h2>
            </div>

            <div class="stat-card">
                <div class="stat-title">
                    <div class="stat-icon">
                        <i data-lucide="calendar-days"></i>
                    </div>
                    <span>Aktivitas Hari Ini</span>
                </div>
                <h2>{{ number_format($todayActivity) }}</h2>
            </div>

        </section>

        {{-- Audit History --}}
        <section class="activity-card">

            {{-- Title --}}
            <div class="activity-card-header">
                <div>
                    <h3>Audit History</h3>
                    <p>Detailed records of system activities</p>
                </div>
            </div>

            {{-- Toolbar --}}
            <form method="GET"
                action="{{ route('admin.logActivity') }}"
                id="filterForm">

                <div class="table-toolbar">

                    {{-- Search --}}
                    <div class="search-box">
                        <i data-lucide="search"></i>

                        <input
                            type="text"
                            name="search"
                            id="searchInput"
                            value="{{ request('search') }}"
                            placeholder="Search audit ID, user, activity, endpoint..."
                        >
                    </div>

                    <div class="table-filters">

                        {{-- Activity Filter --}}
                        <div class="select-wrapper">
                            <i data-lucide="list-filter"></i>

                            <select name="activity" id="activityFilter">
                                <option value="">All Activities</option>

                                @foreach ([
                                    'LOGIN',
                                    'LOGOUT',
                                    'UPDATE_PROFILE',
                                    'CREATE',
                                    'UPDATE',
                                    'DELETE'
                                ] as $activity)
                                    <option value="{{ $activity }}"
                                        {{ request('activity') === $activity ? 'selected' : '' }}>
                                        {{ $activity }}
                                    </option>
                                @endforeach
                            </select>
                        </div>

                        {{-- Result Filter --}}
                        <div class="select-wrapper">
                            <i data-lucide="shield-check"></i>

                            <select name="result" id="resultFilter">
                                <option value="">All Results</option>

                                <option value="SUCCESS"
                                    {{ request('result') === 'SUCCESS' ? 'selected' : '' }}>
                                    SUCCESS
                                </option>

                                <option value="FAILED"
                                    {{ request('result') === 'FAILED' ? 'selected' : '' }}>
                                    FAILED
                                </option>
                            </select>
                        </div>

                        {{-- Date Filter --}}
                        <div class="select-wrapper date-filter">
                            <i data-lucide="calendar-days"></i>

                            <select name="date_range" id="dateFilter">
                                <option value="">All Dates</option>

                                <option value="today"
                                    {{ request('date_range') === 'today' ? 'selected' : '' }}>
                                    Today
                                </option>

                                <option value="7days"
                                    {{ request('date_range') === '7days' ? 'selected' : '' }}>
                                    Last 7 Days
                                </option>

                                <option value="30days"
                                    {{ request('date_range') === '30days' ? 'selected' : '' }}>
                                    Last 30 Days
                                </option>
                            </select>
                        </div>

                        {{-- Reset Filter --}}
                        <a href="{{ route('admin.logActivity') }}"
                            class="reset-filter">
                            Reset
                        </a>

                    </div>
                </div>

            </form>

            {{-- Table --}}
            <div class="table-container">

                <table class="activity-table">

                    <thead>
                        <tr>
                            <th>Audit ID</th>
                            <th>Who</th>
                            <th>What</th>
                            <th>When</th>
                            <th>Where</th>
                            <th>Object</th>
                            <th>Result</th>
                            <th>DB User</th>
                            <th>Request ID</th>
                        </tr>
                    </thead>

                    <tbody id="activityTableBody">

                        @forelse ($logs as $log)

                            @php
                                $activity = $log->what ?? $log->aksi ?? '-';
                                $result = strtoupper($log->result ?? 'UNKNOWN');

                                $eventTime = $log->event_time ?? $log->timestamp;

                                $who = $log->who
                                    ?? $log->aktor
                                    ?? 'Unknown User';

                                $objectName = $log->object_name
                                    ?? $log->objek
                                    ?? '-';

                                $resultClass = match ($result) {
                                    'SUCCESS' => 'success',
                                    'FAILED', 'FAILURE' => 'failed',
                                    default => 'unknown',
                                };
                            @endphp

                            <tr>

                                {{-- Audit ID --}}
                                <td>
                                    <span class="audit-id">
                                        {{ $log->audit_id ?? '-' }}
                                    </span>
                                </td>

                                {{-- Who --}}
                                <td>
                                    <div class="user-cell">
                                        <i data-lucide="user"></i>
                                        <span>{{ $who }}</span>
                                    </div>
                                </td>

                                {{-- What --}}
                                <td>
                                    <span class="activity-name">
                                        {{ $activity }}
                                    </span>
                                </td>

                                {{-- When --}}
                                <td>
                                    <div class="time-cell">
                                        <i data-lucide="clock-3"></i>

                                        <span>
                                            {{ $eventTime
                                                ? $eventTime->format('d/m/Y H:i:s')
                                                : '-' }}
                                        </span>
                                    </div>
                                </td>

                                {{-- Where --}}
                                <td>
                                    <span class="endpoint">
                                        {{ $log->endpoint ?? '-' }}
                                    </span>
                                </td>

                                {{-- Object --}}
                                <td>
                                    <span class="object-name">
                                        {{ $objectName }}
                                    </span>
                                </td>

                                {{-- Result --}}
                                <td>
                                    <span class="result-badge {{ $resultClass }}">
                                        {{ $result }}
                                    </span>
                                </td>

                                {{-- DB User --}}
                                <td>
                                    <span class="db-user">
                                        {{ $log->db_user ?? '-' }}
                                    </span>
                                </td>

                                {{-- Request ID --}}
                                <td>
                                    <span class="request-id">
                                        {{ $log->request_id ?? '-' }}
                                    </span>
                                </td>

                            </tr>

                        @empty

                            <tr>
                                <td colspan="9" class="empty-state">
                                    <i data-lucide="inbox"></i>
                                    <p>Belum ada aktivitas tercatat.</p>
                                </td>
                            </tr>

                        @endforelse

                    </tbody>

                </table>

            </div>

            {{-- Table Footer --}}
            <div class="table-footer">

                <p>
                    Showing

                    <strong>
                        {{ $logs->firstItem() ?? 0 }}
                        -
                        {{ $logs->lastItem() ?? 0 }}
                    </strong>

                    of

                    <strong>{{ $logs->total() }}</strong>

                    entries
                </p>

                {{-- Pagination --}}
                <div class="pagination">

                    {{-- Previous --}}
                    @if ($logs->onFirstPage())
                        <button type="button" disabled>
                            <i data-lucide="chevron-left"></i>
                        </button>
                    @else
                        <a href="{{ $logs->previousPageUrl() }}">
                            <i data-lucide="chevron-left"></i>
                        </a>
                    @endif

                    {{-- Page Numbers --}}
                    @foreach ($logs->getUrlRange(
                        max(1, $logs->currentPage() - 1),
                        min($logs->lastPage(), $logs->currentPage() + 1)
                    ) as $page => $url)

                        <a href="{{ $url }}"
                            class="{{ $logs->currentPage() == $page ? 'active' : '' }}">
                            {{ $page }}
                        </a>

                    @endforeach

                    {{-- Next --}}
                    @if ($logs->hasMorePages())
                        <a href="{{ $logs->nextPageUrl() }}">
                            <i data-lucide="chevron-right"></i>
                        </a>
                    @else
                        <button type="button" disabled>
                            <i data-lucide="chevron-right"></i>
                        </button>
                    @endif

                </div>

            </div>

        </section>

    </main>

    {{-- JavaScript --}}
    <script>

        // Initialize Icons
        lucide.createIcons();

        // Sidebar
        const sidebar = document.querySelector('.sidebar');
        const sidebarToggle = document.getElementById('sidebarToggle');
        const mainContent = document.getElementById('mainContent');

        if (sidebar && sidebarToggle && mainContent) {
            sidebarToggle.addEventListener('click', function () {
                sidebar.classList.toggle('collapsed');
                mainContent.classList.toggle('expanded');
            });
        }

        // Filter
        const filterForm = document.getElementById('filterForm');

        const activityFilter = document.getElementById('activityFilter');
        const resultFilter = document.getElementById('resultFilter');
        const dateFilter = document.getElementById('dateFilter');

        [activityFilter, resultFilter, dateFilter].forEach(filter => {
            filter.addEventListener('change', function () {
                filterForm.submit();
            });
        });

    </script>

</body>
</html>
