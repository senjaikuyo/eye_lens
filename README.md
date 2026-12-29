# EyeLens

EyeLens adalah aplikasi Android untuk membaca teks cetak, dibuat untuk pengguna usia 45 tahun ke atas dan penderita low vision. Pengguna memotret label obat, struk, atau dokumen, lalu teksnya bisa diperbesar atau dibacakan.

Aplikasinya ditulis dengan Flutter. Backend Laravel mengurus akun, sinkronisasi, OCR online, dan panel admin.

Proyek PBL TRPL308.

## Daftar Isi

- [Fitur](#fitur)
- [Struktur Repositori](#struktur-repositori)
- [Prasyarat](#prasyarat)
- [Menjalankan Backend](#menjalankan-backend)
- [Menjalankan Aplikasi](#menjalankan-aplikasi)
- [Build APK Rilis](#build-apk-rilis)
- [Panel Admin](#panel-admin)
- [API](#api)
- [Data dan Keamanan](#data-dan-keamanan)
- [Pengujian](#pengujian)
- [Docker](#docker)
- [Troubleshooting](#troubleshooting)

## Fitur

### Memindai

- Kamera dengan tombol perbesaran 1x, 2x, dan 5x. Perbesaran juga bisa diatur dengan cubit dua jari atau geser satu jari ke atas dan bawah, sampai 10x sesuai kemampuan HP.
- Tombol volume bisa dipakai untuk memotret.
- Gambar bisa diambil dari galeri.
- Tutorial sorot muncul saat layar kamera pertama kali dibuka.

### OCR

| Mode | Cara kerja |
| --- | --- |
| Otomatis (bawaan) | Kalau ada internet, foto dikirim ke backend lalu dibaca Google Gemini. Kalau tidak ada internet atau gagal, aplikasi memakai OCR di HP. |
| Offline | Selalu memakai OCR di HP. Foto tidak dikirim ke mana pun. |

OCR di HP memakai PaddleOCR PP-OCRv5. Modelnya sudah ikut di dalam APK, jadi tidak perlu diunduh.

### Membaca

- Tampilan gambar, dengan teks yang bisa dipilih langsung di atas foto.
- Tampilan teks, dengan ukuran huruf 18 sampai 54.
- Suara Bahasa Indonesia dan Inggris. Bahasa teks dideteksi otomatis.
- Kata yang sedang dibaca disorot, dan layar ikut bergulir.
- Kecepatan 1x, 1.25x, 1.5x, atau 2x, penggeser posisi, dan opsi putar otomatis.

### Riwayat

- Tampilan foto atau daftar.
- Filter Semua, Hari ini, Minggu ini, dan Bulan ini.
- Hapus satu per satu atau sekaligus.

### Akun dan Sinkronisasi

- Daftar dengan kode OTP lewat email, masuk, lupa kata sandi, dan ganti kata sandi.
- Akun diperlukan saat pertama kali memakai aplikasi. Sesudah masuk, aplikasi tetap bisa dipakai tanpa internet. Keluar dari akun membutuhkan internet.
- Teks riwayat dan pengaturan disinkronkan ke server. Di perangkat lain, aplikasi mengambil sampai 50 riwayat terbaru.
- Foto riwayat hanya disimpan di HP.

### Tampilan dan Bantuan

- Tema terang, gelap, atau mengikuti sistem.
- Mode kontras tinggi dan pilihan warna sorotan.
- Bahasa antarmuka Indonesia atau Inggris.
- FAQ dan formulir masukan.

### Platform

Android 7.0 (API 24) ke atas. iOS belum didukung. Proyek ini belum punya folder `ios/`, dan sintesis suara ke berkas audio ditulis khusus untuk Android.

## Struktur Repositori

```text
eye_lens/
├── frontend/              Aplikasi Flutter
│   ├── lib/               config, database, models, services, ui, utils
│   ├── android/           Kode native untuk sintesis suara ke WAV
│   ├── assets/models/     Model PP-OCRv5
│   ├── test/              Tes unit dan widget
│   └── integration_test/  Tes yang berjalan di perangkat
├── backend/               REST API dan panel admin Laravel
├── docker/                Skrip awal database untuk Docker
├── .github/workflows/     CI
└── docker-compose.yml
```

## Prasyarat

| Komponen | Versi | Diuji pada |
| --- | --- | --- |
| PHP | 8.3 ke atas | 8.3 (CI), 8.5.9 |
| Composer | 2.x | 2.10.2 |
| Node.js | `^20.19.0` atau `>=22.12.0` | 22 (CI), 24.19.0 |
| MySQL atau MariaDB | MySQL 8 atau MariaDB 10.11 | MySQL 8.4 |
| Flutter | stable dengan Dart 3.13.3 ke atas | 3.50.1, 3.50.4 (CI) |
| Android SDK dan JDK | JDK 17 ke atas | JDK 25 |

Ekstensi PHP: `pdo_mysql`, `mbstring`, `openssl`, `fileinfo`, `intl`, `bcmath`. Untuk tes backend tambahkan `pdo_sqlite` dan `sqlite3`.

## Menjalankan Backend

### 1. Ambil kode dan pasang dependensi

```bash
git clone https://github.com/senjaikuyo/eye_lens.git
cd eye_lens/backend
composer install
npm install
cp .env.example .env
php artisan key:generate
```

### 2. Buat database

Jalankan SQL ini sebagai root, misalnya lewat HeidiSQL atau phpMyAdmin. Ganti `ganti_password_ini` dengan kata sandimu.

```sql
CREATE DATABASE IF NOT EXISTS db_eyelens CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'eyelens_app'@'127.0.0.1' IDENTIFIED BY 'ganti_password_ini';
GRANT ALL PRIVILEGES ON db_eyelens.* TO 'eyelens_app'@'127.0.0.1';
FLUSH PRIVILEGES;
```

### 3. Isi `.env`

| Variabel | Keterangan |
| --- | --- |
| `DB_PASSWORD` | Sama dengan kata sandi database di atas. |
| `DB_ENCRYPTION_KEY` | **Wajib.** Kunci enkripsi teks riwayat. Jangan diganti setelah ada data, karena data lama tidak bisa dibuka lagi. |
| `MAIL_*` | Akun SMTP untuk mengirim OTP. Lihat [Email OTP](#email-otp). |
| `GEMINI_API_KEY` | Kunci API Gemini untuk OCR online. Kunci ini hanya disimpan di server. |
| `GEMINI_MODEL` | Ganti isian contoh dengan nama model, misalnya `gemini-3.5-flash-lite`. |
| `GEMINI_DAILY_LIMIT` | Kuota OCR online per hari untuk semua pengguna. Bawaan 450. |
| `OTP_*` | Masa berlaku, jeda kirim ulang, dan batas percobaan OTP. |
| `SANCTUM_EXPIRATION` | Masa berlaku token dalam menit. Bawaan 90 hari. |

Membuat nilai acak untuk `DB_ENCRYPTION_KEY`:

```bash
php -r "echo bin2hex(random_bytes(32)), PHP_EOL;"
```

Setiap kali `.env` berubah, jalankan `php artisan config:clear`.

### 4. Migrasi, aset, dan server

```bash
php artisan migrate --seed
npm run build
php artisan serve --host=0.0.0.0 --port=8000
```

Di terminal kedua, jalankan pekerja antrean:

```bash
php artisan queue:work
```

> Email OTP dikirim lewat antrean. Tanpa `queue:work`, aplikasi bilang kode sedang dikirim, tetapi emailnya tidak pernah sampai. Alternatif untuk pengembangan: set `QUEUE_CONNECTION=sync` di `.env`.

### Email OTP

Contoh dengan Gmail. Aktifkan Verifikasi 2 Langkah, lalu buat [App Password](https://myaccount.google.com/apppasswords).

```env
MAIL_MAILER=smtp
MAIL_SCHEME=smtp
MAIL_HOST=smtp.gmail.com
MAIL_PORT=587
MAIL_USERNAME=email_anda@gmail.com
MAIL_PASSWORD=app_password_16_digit
MAIL_FROM_ADDRESS=email_anda@gmail.com
MAIL_FROM_NAME="EyeLens"
```

Uji koneksi SMTP:

```bash
php artisan mail:test email_anda@gmail.com
```

Perintah ini mengirim langsung tanpa antrean. Kalau berhasil tetapi OTP tetap tidak masuk, periksa `queue:work`.

Tanpa SMTP, set `MAIL_MAILER=log`. Kode OTP akan tercatat di `storage/logs/laravel.log`.

## Menjalankan Aplikasi

```bash
cd frontend
flutter pub get
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000/api
```

Ganti alamatnya sesuai tempat aplikasi berjalan:

| Perangkat | `API_BASE_URL` |
| --- | --- |
| Emulator Android | `http://10.0.2.2:8000/api` |
| HP fisik | `http://<IP komputer>:8000/api` |

> Tanpa `--dart-define`, aplikasi memakai **server produksi** EyeLens ([auth_session_storage.dart](frontend/lib/services/auth/auth_session_storage.dart)). Selalu sertakan alamat lokal saat mengembangkan.

Untuk HP fisik, pastikan server berjalan dengan `--host=0.0.0.0`, HP dan komputer satu jaringan, dan port 8000 terbuka di firewall.

Untuk mencoba tampilan tanpa server, tambahkan `--dart-define=STATIC_LOGIN=true`. Login menerima isian apa pun dan sinkronisasi dimatikan. Jangan dipakai untuk rilis.

## Build APK Rilis

Build rilis memakai kunci sendiri. Buat sekali, lalu simpan baik-baik. Kalau kunci hilang, aplikasi yang sudah terpasang tidak bisa di-update.

```powershell
keytool -genkey -v -keystore "$env:USERPROFILE\eyelens-release.jks" -keyalg RSA -keysize 2048 -validity 10000 -alias eyelens -dname "CN=EyeLens, O=senjaikuyo, C=ID"
```

Buat `frontend/android/key.properties`. File ini tidak ikut Git. Tanpa file ini build rilis sengaja gagal, sedangkan build debug tetap jalan. Tulis path dengan garis miring `/`.

```properties
storePassword=<password keystore>
keyPassword=<password keystore>
keyAlias=eyelens
storeFile=C:/Users/<nama>/eyelens-release.jks
```

Lalu build dari folder `frontend/`:

```bash
flutter build apk --release --split-per-abi
```

Hasilnya ada di `build/app/outputs/flutter-apk/`. Untuk hampir semua HP baru, pakai `app-arm64-v8a-release.apk` (sekitar 40 MB).

ID aplikasi adalah `com.senjaikuyo.eyelens`. APK lama dengan ID `com.example.eye_lens` terpasang sebagai aplikasi terpisah, jadi hapus secara manual. Karena dipasang di luar Play Store, Play Protect bisa meminta pemindaian sebelum instalasi.

## Panel Admin

| URL | Isi |
| --- | --- |
| `/` | Login admin |
| `/admin/dashboard` | Ringkasan aktivitas dan masukan terbaru |
| `/admin/logActivity` | Log aktivitas dengan pencarian dan filter |
| `/admin/feedback` | Masukan pengguna |

Isi `ADMIN_PASSWORD` di `backend/.env` sebelum `php artisan migrate --seed`. Emailnya dari `ADMIN_EMAIL` (bawaan `admin@gmail.com`). Kalau `ADMIN_PASSWORD` kosong, akun admin tidak dibuat.

Untuk mengganti kata sandi admin yang sudah ada:

```bash
php artisan tinker --execute="App\Models\User::where('email','admin@gmail.com')->first()->update(['password' => 'KataSandiBaruYangKuat']);"
```

Menjalankan seeder lagi akan memasang kata sandi dari `ADMIN_PASSWORD`.

## API

Semua alamat diawali `/api`. Endpoint bertanda token memakai header `Authorization: Bearer <token>`.

| Metode | Alamat | Token | Batas per menit |
| --- | --- | --- | --- |
| POST | `/register/send-otp` | Tidak | 10 |
| POST | `/register/verify-otp` | Tidak | 10 |
| POST | `/register` | Tidak | 10 |
| POST | `/login` | Tidak | 10 |
| POST | `/forgot-password/send-otp` | Tidak | 10 |
| POST | `/forgot-password/verify` | Tidak | 10 |
| POST | `/forgot-password/reset` | Tidak | 10 |
| POST | `/logout` | Ya | Tidak dibatasi |
| GET | `/me` | Ya | Tidak dibatasi |
| PUT | `/change-password` | Ya | 10 |
| POST | `/sync` | Ya | Tidak dibatasi |
| GET | `/riwayat` | Ya | 60 |
| DELETE | `/riwayat` | Ya | 60 |
| DELETE | `/riwayat/{clientUuid}` | Ya | 60 |
| PUT | `/pengaturan` | Ya | Tidak dibatasi |
| POST | `/masukan` | Ya | Tidak dibatasi |
| POST | `/ocr/online` | Ya | 10 |
| GET | `/admin/masukan` | Ya, admin | Tidak dibatasi |

`/ocr/online` menerima gambar JPG, PNG, atau WebP sampai 5 MB. Pemeriksaan kesehatan server ada di `/up` (tanpa awalan `/api`).

## Data dan Keamanan

**Yang dikirim dari HP**

- Teks hasil bacaan dan pengaturan, saat sinkronisasi.
- Foto, hanya pada mode OCR Otomatis saat ada internet. Backend meneruskannya ke Google Gemini dan tidak menyimpannya.
- Masukan yang ditulis pengguna.

**Perlindungan di server**

- Judul dan isi riwayat dienkripsi AES-256-GCM di database.
- Kata sandi minimal 8 karakter, berisi huruf besar, huruf kecil, angka, dan simbol.
- OTP 6 digit disimpan sebagai hash, berlaku 5 menit, maksimal 5 percobaan, dan kirim ulang dijeda 60 detik.
- Reset kata sandi mencabut semua token. Ganti kata sandi mencabut token perangkat lain.
- Aktivitas penting dicatat di tabel `audit_log`.

Untuk data lama yang belum terenkripsi:

```bash
php artisan riwayat:encrypt-legacy --dry-run
php artisan riwayat:encrypt-legacy
```

## Pengujian

Backend memakai SQLite di memori, jadi database MySQL tidak tersentuh.

```bash
cd backend
php artisan test
```

Kalau muncul `could not find driver`, aktifkan `extension=pdo_sqlite` dan `extension=sqlite3` di `php.ini`.

Aplikasi:

```bash
cd frontend
flutter analyze --no-fatal-infos
flutter test
```

Tes integrasi membutuhkan HP atau emulator: `flutter test integration_test`.

GitHub Actions menjalankan tes backend, `flutter analyze`, dan `flutter test` pada setiap push ke `main` dan setiap pull request.

## Docker

Docker menjalankan PHP-FPM, nginx, MariaDB, dan phpMyAdmin.

```bash
cp .env.example .env          # isi keempat kata sandi database
cd backend
cp .env.example .env
php artisan key:generate
npm install
npm run build
cd ..
docker compose up -d --build
docker compose exec app php artisan migrate --seed
docker compose exec -T db sh -c 'mariadb -uroot -p"$MYSQL_ROOT_PASSWORD"' < docker/mysql/auditor.sql
docker compose exec app php artisan queue:work
```

Ada dua berkas `.env`:

- `.env` di folder utama: kata sandi database, dibaca `docker-compose.yml`. Compose menolak jalan kalau ada yang kosong.
- `backend/.env`: `APP_KEY`, `DB_ENCRYPTION_KEY`, `ADMIN_PASSWORD`, `MAIL_*`, dan `GEMINI_*`.

Alamat layanan:

- API dan panel admin: `http://localhost:8000`
- phpMyAdmin: `http://localhost:8080`, hanya dari server itu sendiri
- MariaDB: port `3307`, hanya dari server itu sendiri

Dari komputer lain, phpMyAdmin dan MariaDB diakses lewat tunnel SSH.

Aset panel perlu dibangun di komputer (`npm run build`), karena folder `backend/` dipasang langsung ke dalam container.

Skrip [docker/mysql/init.sh](docker/mysql/init.sh) membuat akun database terpisah untuk audit dan backup. Skrip ini hanya jalan saat volume database masih kosong.

**Memperbarui server lama:** buat `.env` di folder utama dengan kata sandi yang sedang dipakai database, dan isi `APP_KEY` di `backend/.env` dengan kunci yang selama ini dipakai server. Kalau `APP_KEY` berbeda, riwayat format lama tidak bisa dibuka.

Matikan dengan `docker compose down`.

### Memindahkan ke komputer tanpa internet

```bash
docker save -o eyelens.tar eyelens:latest nginx:alpine mariadb:10.11 phpmyadmin/phpmyadmin
```

Salin `eyelens.tar`, `docker-compose.yml`, folder `docker/`, dan folder `backend/` (termasuk `.env` dan `public/build`), lalu:

```bash
docker load -i eyelens.tar
docker compose up -d
docker compose exec app php artisan migrate --seed
```

## Troubleshooting

| Gejala | Solusi |
| --- | --- |
| `No application encryption key has been specified` | Jalankan `php artisan key:generate`. |
| `Access denied for user` | Cocokkan `DB_*` di `.env` dengan database yang dibuat. |
| `Unable to locate file in Vite manifest` | Jalankan `npm run build`. |
| OTP tidak pernah sampai | Jalankan `php artisan queue:work`, lalu cek `php artisan mail:test`. |
| Sinkronisasi gagal dengan pesan `DB_ENCRYPTION_KEY belum dikonfigurasi` di log | Isi `DB_ENCRYPTION_KEY`, lalu `php artisan config:clear`. |
| OCR online selalu jatuh ke OCR di HP | Cek `GEMINI_API_KEY`, `GEMINI_MODEL`, kuota harian, dan `storage/logs/laravel.log`. |
| Foto ditolak saat OCR online di server lokal | Set `upload_max_filesize=6M` dan `post_max_size=8M` di `php.ini`. |
| HP tidak bisa terhubung ke API lokal | Pakai `--host=0.0.0.0`, IP LAN, dan buka port 8000 di firewall. |
| `android/key.properties belum ada` saat build | Lihat [Build APK Rilis](#build-apk-rilis). |

## Lisensi Pihak Ketiga

Model PaddleOCR PP-OCRv5 dan plugin `mobile_ocr` dijelaskan di [THIRD_PARTY_NOTICES.md](frontend/THIRD_PARTY_NOTICES.md).
