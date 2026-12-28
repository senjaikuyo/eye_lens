# EyeLens Backend

REST API dan panel admin untuk aplikasi EyeLens, dibuat dengan Laravel.

Cara memasang, isian `.env`, daftar endpoint, dan pengujian ada di [README utama](../README.md#menjalankan-backend).

## Perintah yang Sering Dipakai

Jalankan dari folder `backend/`.

| Perintah | Kegunaan |
| --- | --- |
| `php artisan serve --host=0.0.0.0 --port=8000` | Server lokal |
| `php artisan queue:work` | Mengirim email OTP |
| `php artisan test` | Tes dengan SQLite di memori |
| `vendor/bin/pint --dirty` | Merapikan gaya kode |
| `php artisan mail:test <email>` | Uji SMTP |
| `php artisan riwayat:encrypt-legacy --dry-run` | Cek riwayat lama yang belum terenkripsi |

## Letak Kode

| Folder | Isi |
| --- | --- |
| `app/Http/Controllers` | Endpoint API dan halaman admin |
| `app/Services` | Autentikasi, log audit, masukan, OCR Gemini |
| `app/Models` | Model, termasuk enkripsi teks riwayat |
| `resources/views` | Panel admin dan email OTP |
| `routes` | `api.php` dan `web.php` |
| `tests` | Tes unit dan fitur |
