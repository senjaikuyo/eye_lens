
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
            <h1>Log Activity</h1>
            <p>View user activity</p>
        </header>

        {{-- Statistics --}}
        <section class="statistics">

            {{-- Total Activity --}}
            <div class="stat-card">
                <div class="stat-title">
                    <div class="stat-icon">
                        <i data-lucide="activity"></i>
                    </div>
                    <span>Total Aktivitas</span>
                </div>

                <h2>{{ number_format($totalActivity) }}</h2>
            </div>

            {{-- Total User --}}
            <div class="stat-card">
                <div class="stat-title">
                    <div class="stat-icon">
                        <i data-lucide="calendar-days"></i>
                    </div>
                    <span>Total Pengguna</span>
                </div>

                <h2>{{ number_format($totalUser) }}</h2>
            </div>

            {{-- Today Activity --}}
            <div class="stat-card">
                <div class="stat-title">
                    <div class="stat-icon">
                        <i data-lucide="message-circle"></i>
                    </div>
                    <span>Aktivitas Hari Ini</span>
                </div>

                <h2>{{ number_format($todayActivity) }}</h2>
            </div>

        </section>

        {{-- Activity History --}}
        <section class="activity-card">

            {{-- Title --}}
            <div class="activity-card-header">
                <div>
                    <h3>Activity History</h3>
                    <p>Riwayat aktivitas pengguna EyeLens</p>
                </div>
            </div>

            {{-- Toolbar --}}
            <form method="GET" action="{{ url()->current() }}" id="filterForm">

                <div class="table-toolbar">

                    {{-- Search --}}
                    <div class="search-box">
                        <i data-lucide="search"></i>

                        <input
                            type="text"
                            name="search"
                            id="searchInput"
                            value="{{ request('search') }}"
                            placeholder="Search by username..."
                        >
                    </div>

                    <div class="table-filters">

                        {{-- Activity Filter --}}
                        <div class="select-wrapper">
                            <i data-lucide="list-filter"></i>

                            <select name="activity" id="activityFilter">
                                <option value="">All Activities</option>

                                <option value="login"
                                    {{ request('activity') === 'login' ? 'selected' : '' }}>
                                    Login
                                </option>

                                <option value="logout"
                                    {{ request('activity') === 'logout' ? 'selected' : '' }}>
                                    Logout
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

                    </div>

                </div>

            </form>

            {{-- Table --}}
            <div class="table-container">

                <table class="activity-table">

                    <thead>
                        <tr>
                            <th class="time-column">Time</th>
                            <th class="user-column">User</th>
                            <th class="activity-column">Log</th>
                        </tr>
                    </thead>

                    <tbody id="activityTableBody">

                        @forelse ($logs as $log)

                            @php
                                $activity = strtolower(trim($log->aksi ?? ''));
                            @endphp

                            <tr data-activity="{{ $activity }}">

                                {{-- Time --}}
                                <td>
                                    <div class="time-cell">
                                        <i data-lucide="clock-3"></i>

                                        <span>
                                            {{ $log->timestamp
                                                ? $log->timestamp->format('d/m/Y H:i')
                                                : '-' }}
                                        </span>
                                    </div>
                                </td>

                                {{-- User --}}
                                <td>
                                    {{ $log->aktor ?? 'Unknown User' }}
                                </td>

                                {{-- Activity --}}
                                <td>
                                    <div class="activity-log">

                                        <span class="activity-dot"></span>

                                        <div>
                                            <strong>
                                                {{ $log->aksi ?? 'Unknown Activity' }}
                                            </strong>

                                            @if ($log->objek)
                                                - {{ $log->objek }}
                                            @endif

                                            @if ($log->keterangan)
                                                <small>
                                                    {{ $log->keterangan }}
                                                </small>
                                            @endif

                                            @if ($log->result)
                                                <small>
                                                    Status: {{ $log->result }}
                                                </small>
                                            @endif
                                        </div>

                                    </div>
                                </td>

                            </tr>

                        @empty

                            <tr>
                                <td colspan="3" style="text-align: center; padding: 30px;">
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

        lucide.createIcons();

        // =========================
        // SIDEBAR
        // =========================

        const sidebar = document.querySelector('.sidebar');

        const sidebarToggle = document.getElementById('sidebarToggle');

        const mainContent = document.getElementById('mainContent');

        if (sidebar && sidebarToggle && mainContent) {

            sidebarToggle.addEventListener('click', function () {

                sidebar.classList.toggle('collapsed');

                mainContent.classList.toggle('expanded');

            });

        }

        // =========================
        // FILTER
        // =========================

        const filterForm = document.getElementById('filterForm');

        const activityFilter = document.getElementById('activityFilter');

        const dateFilter = document.getElementById('dateFilter');

        activityFilter.addEventListener('change', function () {
            filterForm.submit();
        });

        dateFilter.addEventListener('change', function () {
            filterForm.submit();
        });

    </script>

</body>
</html>
