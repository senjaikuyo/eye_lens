
<!DOCTYPE html>
<html lang="id">

<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">

    <title>Dashboard Admin | EyeLens</title>
    <link rel="icon" type="image/png" href="{{ asset('images/logo.png') }}">

    @vite([
        'resources/css/admin/sidebar.css',
        'resources/css/admin/dashboard.css'
    ])

    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Poppins:wght@400;500;600;700&display=swap" rel="stylesheet">

    <script src="https://unpkg.com/lucide@latest"></script>
</head>

<body>

    @include('components.sidebar')

    <main class="main-content" id="mainContent">

        {{-- HEADER --}}
        <header class="dashboard-header">
            <h1>Dashboard</h1>
            <p>Welcome Admin</p>
        </header>

        {{-- STATISTICS --}}
        <section class="statistics">

            <div class="stat-card">
                <div class="stat-title">
                    <div class="stat-icon">
                        <i data-lucide="activity"></i>
                    </div>
                    <span>Total Aktivitas</span>
                </div>
                <h2>{{ $totalActivity ?? 0 }}</h2>
            </div>

            <div class="stat-card">
                <div class="stat-title">
                    <div class="stat-icon">
                        <i data-lucide="calendar-days"></i>
                    </div>
                    <span>Hari Ini</span>
                </div>
                <h2>{{ $todayActivity ?? 0 }}</h2>
            </div>

            <div class="stat-card">
                <div class="stat-title">
                    <div class="stat-icon">
                        <i data-lucide="message-circle"></i>
                    </div>
                    <span>Total Feedback</span>
                </div>
                <h2>120</h2>
            </div>

        </section>

        {{-- NEW ACTIVITY --}}
        <section class="dashboard-card">

            <div class="card-header">
                <div>
                    <h3>New Activity</h3>
                    <p>Aktivitas terbaru dari pengguna</p>
                </div>

                <a href="{{ route('admin.logActivity') }}"
                   class="view-all-button"
                   title="Lihat semua aktivitas">
                    <i data-lucide="arrow-up-right"></i>
                </a>
            </div>

            <div class="card-list">

                @forelse ($recentLogs as $log)

                    @php
                        $activity = strtoupper($log->what ?? '');
                        $result = strtoupper($log->result ?? 'UNKNOWN');

                        $icon = match (true) {
                            str_contains($activity, 'LOGIN') => 'log-in',
                            str_contains($activity, 'LOGOUT') => 'log-out',
                            str_contains($activity, 'CREATE') => 'plus-circle',
                            str_contains($activity, 'UPDATE') => 'edit',
                            str_contains($activity, 'DELETE') => 'trash-2',
                            default => 'activity',
                        };
                    @endphp

                    <div class="list-item">

                        <div class="list-icon">
                            <i data-lucide="{{ $icon }}"></i>
                        </div>

                        <div class="list-content">

                            <p class="list-title">
                                {{ $log->what }}
                            </p>

                            <p class="list-description">
                                {{ $log->who }}
                                <span>•</span>
                                {{ $log->object_name }}
                            </p>

                        </div>

                        <span class="time-badge">
                            {{ $log->event_time?->diffForHumans() ?? '-' }}
                        </span>

                    </div>

                @empty

                    <div class="list-item">
                        <div class="list-content">
                            <p class="list-title">
                                Belum ada aktivitas
                            </p>
                            <p class="list-description">
                                Aktivitas pengguna akan muncul di sini.
                            </p>
                        </div>
                    </div>

                @endforelse

            </div>

        </section>

        {{-- NEW FEEDBACK --}}
        <section class="dashboard-card">

            <div class="card-header">
                <div>
                    <h3>New Feedback</h3>
                    <p>Feedback terbaru dari pengguna</p>
                </div>

                <a href="{{ route('admin.feedback') }}"
                   class="view-all-button"
                   title="Lihat semua feedback">
                    <i data-lucide="arrow-up-right"></i>
                </a>
            </div>

            <div class="card-list">

                <div class="list-item">
                    <div class="list-icon">
                        <i data-lucide="message-square-text"></i>
                    </div>

                    <div class="list-content">
                        <p class="list-title">
                            Akurasi pembacaan teksnya tepat
                        </p>
                        <p class="list-description">
                            Feedback dari pengguna
                        </p>
                    </div>

                    <span class="time-badge">Hari ini</span>
                </div>

                <div class="list-item">
                    <div class="list-icon">
                        <i data-lucide="message-square-text"></i>
                    </div>

                    <div class="list-content">
                        <p class="list-title">
                            Teks hasil pembacaan cukup jelas
                        </p>
                        <p class="list-description">
                            Feedback dari pengguna
                        </p>
                    </div>

                    <span class="time-badge">Kemarin</span>
                </div>

                <div class="list-item">
                    <div class="list-icon">
                        <i data-lucide="message-square-text"></i>
                    </div>

                    <div class="list-content">
                        <p class="list-title">
                            Tambahkan menu dari dokumen
                        </p>
                        <p class="list-description">
                            Feedback dari pengguna
                        </p>
                    </div>

                    <span class="time-badge">3 hari lalu</span>
                </div>

            </div>

        </section>

    </main>

    {{-- JAVASCRIPT --}}
    <script>
        lucide.createIcons();

        const sidebar = document.querySelector('.sidebar');
        const sidebarToggle = document.getElementById('sidebarToggle');
        const mainContent = document.getElementById('mainContent');

        if (sidebarToggle && sidebar && mainContent) {
            sidebarToggle.addEventListener('click', function () {
                sidebar.classList.toggle('collapsed');
                mainContent.classList.toggle('expanded');
            });
        }
    </script>

</body>
</html>
