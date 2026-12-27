<?php

return [
    // Token aplikasi kedaluwarsa setelah 90 hari (dalam menit).
    'expiration' => (int) env('SANCTUM_EXPIRATION', 60 * 24 * 90),
];
