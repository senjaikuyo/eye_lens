<!DOCTYPE html>
<html lang="en">

<head>

    <meta charset="UTF-8">

    <meta name="viewport" content="width=device-width, initial-scale=1.0">

    <title>Feedback | EyeLens</title>
    <link rel="icon" type="image/png" href="{{ asset('images/logo.png') }}">


    @vite([
        'resources/css/admin/sidebar.css',
        'resources/css/admin/feedback.css'
    ])


    {{-- Google Font --}}

    <link rel="preconnect" href="https://fonts.googleapis.com">

    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>

    <link href="https://fonts.googleapis.com/css2?family=Poppins:wght@400;500;600;700&display=swap" rel="stylesheet">


    {{-- Lucide --}}

    <script src="https://unpkg.com/lucide@latest"></script>

</head>


<body>


    {{-- SIDEBAR --}}

    @include('components.sidebar')



    {{-- MAIN CONTENT --}}

    <main class="main-content" id="mainContent">


        {{-- HEADER --}}

        <header class="page-header">

            <h1>Feedback</h1>

            <p>
                View feedback from EyeLens users
            </p>

        </header>



        {{-- STATISTICS --}}

        <section class="statistics">


            {{-- TOTAL FEEDBACK --}}

            <div class="stat-card">

                <div class="stat-title">

                    <div class="stat-icon">

                        <i data-lucide="message-circle"></i>

                    </div>

                    <span>Total Feedback</span>

                </div>

                <h2>{{ $totalFeedback ?? 0 }}</h2>

            </div>



            {{-- TODAY --}}

            <div class="stat-card">

                <div class="stat-title">

                    <div class="stat-icon">

                        <i data-lucide="calendar-days"></i>

                    </div>

                    <span>Feedback Hari Ini</span>

                </div>

                <h2>{{ $todayFeedback ?? 0 }}</h2>

            </div>



            {{-- THIS WEEK --}}

            <div class="stat-card">

                <div class="stat-title">

                    <div class="stat-icon">

                        <i data-lucide="calendar-range"></i>

                    </div>

                    <span>Minggu Ini</span>

                </div>

                <h2>{{ $weekFeedback ?? 0 }}</h2>

            </div>


        </section>



        {{-- FEEDBACK CONTAINER --}}

        <section class="feedback-card">


            {{-- HEADER --}}

            <div class="feedback-card-header">

                <div>

                    <h3>User Feedback</h3>

                    <p>
                        Feedback terbaru dari pengguna EyeLens
                    </p>

                </div>

            </div>



            {{-- TOOLBAR --}}

            <form method="GET" action="{{ route('admin.feedback') }}" class="feedback-toolbar" id="feedbackFilterForm">


                {{-- SEARCH --}}

                <div class="search-box">

                    <i data-lucide="search"></i>

                    <input type="text" name="search" id="feedbackSearch" value="{{ $search ?? '' }}" placeholder="Search feedback...">

                </div>



                {{-- FILTER --}}

                <div class="select-wrapper">

                    <i data-lucide="list-filter"></i>

                    <select name="period" id="feedbackPeriod" onchange="this.form.submit()">

                        <option value="all" {{ ($period ?? 'all') === 'all' ? 'selected' : '' }}>
                            All Feedback
                        </option>

                        <option value="today" {{ ($period ?? '') === 'today' ? 'selected' : '' }}>
                            Today
                        </option>

                        <option value="week" {{ ($period ?? '') === 'week' ? 'selected' : '' }}>
                            This Week
                        </option>

                    </select>

                </div>


            </form>



            {{-- FEEDBACK LIST --}}

            <div class="feedback-list" id="feedbackList">

                @forelse ($masukans as $item)
                    <article class="feedback-item">

                        <div class="feedback-avatar">

                            <i data-lucide="user"></i>

                        </div>


                        <div class="feedback-content">

                            <div class="feedback-user">

                                <h4>{{ $item->user->name ?? 'Pengguna' }}</h4>

                                <span>{{ $item->created_at?->translatedFormat('d M Y, H:i') ?? '-' }}</span>

                            </div>


                            <p>
                                {{ $item->pesan }}
                            </p>

                        </div>


                        <button type="button" class="feedback-action" title="{{ $item->user->email ?? '' }}">

                            <i data-lucide="ellipsis"></i>

                        </button>

                    </article>
                @empty
                    <article class="feedback-item">
                        <div class="feedback-content">
                            <p>Belum ada feedback yang sesuai dengan filter saat ini.</p>
                        </div>
                    </article>
                @endforelse

            </div>



            {{-- FOOTER --}}

            <div class="feedback-footer">

                <p>
                    Showing
                    <strong>{{ $masukans->firstItem() ?? 0 }} - {{ $masukans->lastItem() ?? 0 }}</strong>
                    of
                    <strong>{{ $masukans->total() }}</strong>
                    feedback
                </p>


                @if ($masukans->hasPages())
                    <div class="pagination">

                        @if ($masukans->onFirstPage())
                            <button type="button" disabled>
                                <i data-lucide="chevron-left"></i>
                            </button>
                        @else
                            <a href="{{ $masukans->previousPageUrl() }}" class="page-link">
                                <button type="button">
                                    <i data-lucide="chevron-left"></i>
                                </button>
                            </a>
                        @endif

                        @for ($page = 1; $page <= $masukans->lastPage(); $page++)
                            <a href="{{ $masukans->url($page) }}">
                                <button type="button" class="{{ $page === $masukans->currentPage() ? 'active' : '' }}">
                                    {{ $page }}
                                </button>
                            </a>
                        @endfor

                        @if ($masukans->hasMorePages())
                            <a href="{{ $masukans->nextPageUrl() }}" class="page-link">
                                <button type="button">
                                    <i data-lucide="chevron-right"></i>
                                </button>
                            </a>
                        @else
                            <button type="button" disabled>
                                <i data-lucide="chevron-right"></i>
                            </button>
                        @endif

                    </div>
                @endif

            </div>


        </section>


    </main>



    <script>

        lucide.createIcons();


        // ======================================
        // SIDEBAR
        // ======================================

        const sidebar =
            document.querySelector('.sidebar');

        const sidebarToggle =
            document.getElementById('sidebarToggle');

        const mainContent =
            document.getElementById('mainContent');


        if (sidebarToggle && sidebar && mainContent) {
            sidebarToggle.addEventListener(
                'click',
                function () {

                    sidebar.classList.toggle('collapsed');

                    mainContent.classList.toggle('expanded');

                }
            );
        }



        // ======================================
        // SEARCH FEEDBACK (INSTANT FILTER)
        // ======================================

        const searchInput =
            document.getElementById('feedbackSearch');

        const feedbackItems =
            document.querySelectorAll('#feedbackList .feedback-item');


        if (searchInput) {
            searchInput.addEventListener(
                'input',
                function () {

                    const keyword =
                        searchInput.value.toLowerCase();


                    feedbackItems.forEach(function (item) {

                        const content =
                            item.innerText.toLowerCase();


                        if (content.includes(keyword)) {

                            item.style.display = 'flex';

                        } else {

                            item.style.display = 'none';

                        }

                    });

                }
            );
        }

    </script>


</body>

</html>