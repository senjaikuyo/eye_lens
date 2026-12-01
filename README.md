# EyeLens

**EyeLens** adalah aplikasi pembaca teks mandiri berbasis mobile (*Flutter*) dan backend cloud (*Laravel*) yang dirancang khusus untuk membantu **lansia (45+ tahun) dengan presbiopia** dan penderita **low vision**. Aplikasi ini mengusung arsitektur **Hybrid Offline-First**, memungkinkan pengguna memotret dan mendengarkan teks obat, struk, atau dokumen cetak secara instan tanpa membutuhkan kuota internet.

---

## Fitur Utama
- **Digital Magnifier (1.0x – 10.0x)**: Perbesaran kamera fleksibel via slider kanan atau swipe 1 jari vertikal.
- **On-Device OCR**: Ekstraksi teks aksara Latin langsung di memori RAM via Google ML Kit tanpa internet.
- **Text-to-Speech (TTS) & Auto-Scroll**: Pembacaan suara otomatis dengan penyorotan kata aktif yang otomatis bergulir mengikuti alur bacaan.
- **Sinkronisasi Offline-First**: Riwayat dan pengaturan disimpan lokal (SQLite) lalu disinkronkan ke server saat online.
- **Panel Admin**: Login admin, dasbor, log aktivitas, dan halaman Masukan (feedback) pengguna.

---

## Struktur Monorepo
```text
eye_lens/
├── backend/     # REST API & panel admin Laravel (Sanctum, MySQL/MariaDB)
├── frontend/    # Aplikasi mobile Flutter (Android, iOS)
├── docker/      # Konfigurasi pendukung Docker (MySQL init, nginx)
└── docker-compose.yml
```

---

## Prasyarat

| Komponen | Versi minimum | Diuji pada |
| --- | --- | --- |
| PHP | 8.3+ (lihat `backend/composer.json`) | 8.5.9 |
| Composer | 2.x | 2.10.2 |
| Node.js | `^20.19.0` atau `>=22.12.0` (syarat Vite 8) | 24.19.0 |
| npm | 10+ | 12.0.2 |
| MySQL / MariaDB | MySQL 8 / MariaDB 10.11 | MySQL 8.4 |
| Flutter | stable dengan **Dart >= 3.13.3** | Flutter 3.50.1 (Dart 3.14) |
| Android SDK | untuk build/run APK | — |

Ekstensi PHP yang dibutuhkan backend: `ctype`, `filter`, `hash`, `mbstring`, `openssl`, `session`, `tokenizer`, `pdo`, `pdo_mysql`.
Untuk menjalankan **test backend** tambahkan `pdo_sqlite`, `sqlite3`, serta `dom`, `xml`, dan `xmlwriter` (biasanya sudah ikut paket PHP) — dibahas di bagian [Test](#4-menjalankan-test).

---

## Setup Cepat

Jika semua prasyarat sudah terpasang dan database sudah dibuat (lihat [2.3](#23-siapkan-database-mysqlmariadb)):

```bash
# Backend
cd backend
composer install
cp .env.example .env          # Windows cmd: copy .env.example .env
php artisan key:generate
php artisan migrate --seed
npm install
npm run build
php artisan serve --host=0.0.0.0 --port=8000

# Frontend (terminal lain)
cd ../frontend
flutter pub get
flutter run
```

---

## 1. Clone Repositori

```bash
git clone <URL-REPOSITORI> eye_lens
cd eye_lens
```

---

## 2. Setup Backend (Laravel)

Semua perintah di bagian ini dijalankan dari folder `backend/`.

### 2.1 Pasang dependensi PHP dan Node.js

```bash
cd backend
composer install
npm install
```

> `npm ci` juga bisa dipakai untuk instalasi yang persis mengikuti `package-lock.json`.

### 2.2 Buat file environment dan application key

```bash
cp .env.example .env          # Windows cmd: copy .env.example .env
php artisan key:generate
```

> Di **PowerShell**, `cp` adalah alias `Copy-Item`, jadi perintah di atas tetap jalan. Di **cmd/Cmder**, gunakan `copy .env.example .env`.

Perintah `key:generate` mengisi `APP_KEY` di `.env`. Tanpa langkah ini Laravel akan menolak berjalan dengan error *"No application encryption key has been specified"*.

Nilai default `.env.example` sudah disesuaikan dengan database lokal yang dibuat di langkah berikut (`db_eyelens` / `eyelens_app` / `eyelens123`). Jika memakai kredensial lain, ubah bagian ini di `.env`:

```env
APP_URL=http://localhost:8000

DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=db_eyelens
DB_USERNAME=eyelens_app
DB_PASSWORD=eyelens123
```

Setiap kali `.env` diubah, bersihkan cache konfigurasi:

```bash
php artisan config:clear
```

### 2.3 Siapkan database MySQL/MariaDB

Buat database dan user aplikasi. Pilih salah satu cara berikut.

**Linux/macOS (terminal):**
```bash
sudo mariadb -e "CREATE DATABASE IF NOT EXISTS db_eyelens CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'eyelens_app'@'127.0.0.1' IDENTIFIED BY 'eyelens123';
GRANT ALL PRIVILEGES ON db_eyelens.* TO 'eyelens_app'@'127.0.0.1';
FLUSH PRIVILEGES;"
```

**Windows (cmd / Cmder / PowerShell):**
```bat
"C:\laragon\bin\mysql\mysql-8.4.3-winx64\bin\mysql.exe" -u root -e "CREATE DATABASE IF NOT EXISTS db_eyelens CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; CREATE USER IF NOT EXISTS 'eyelens_app'@'127.0.0.1' IDENTIFIED BY 'eyelens123'; GRANT ALL PRIVILEGES ON db_eyelens.* TO 'eyelens_app'@'127.0.0.1'; FLUSH PRIVILEGES;"
```

> Di **PowerShell**, awali path dengan `&`: `& "C:\laragon\...\mysql.exe" -u root -e "..."`. Di **cmd/Cmder** jangan pakai `&` (bisa error `& was unexpected at this time`).

**Lewat phpMyAdmin/HeidiSQL:** buat database `db_eyelens`, lalu jalankan SQL berikut:

```sql
CREATE USER IF NOT EXISTS 'eyelens_app'@'127.0.0.1' IDENTIFIED BY 'eyelens123';
GRANT ALL PRIVILEGES ON db_eyelens.* TO 'eyelens_app'@'127.0.0.1';
FLUSH PRIVILEGES;
```

Cek koneksi:

```bash
# Linux/macOS
mariadb -u eyelens_app -peyelens123 -h 127.0.0.1 -e "SELECT DATABASE();" db_eyelens
```

```bat
:: Windows (cmd/Cmder; PowerShell: tambahkan & di depan path)
"C:\laragon\bin\mysql\mysql-8.4.3-winx64\bin\mysql.exe" -u eyelens_app -peyelens123 -h 127.0.0.1 -e "SELECT DATABASE();" db_eyelens
```

### 2.4 Jalankan migrasi dan seeder

```bash
php artisan migrate --seed
```

Perintah ini membuat seluruh tabel (termasuk `audit_log` dengan skema terbaru) dan menambahkan akun admin bawaan. Untuk mengulang dari database kosong:

```bash
php artisan migrate:fresh --seed
```

> **Peringatan:** `migrate:fresh` menghapus seluruh data di database. Jangan jalankan di database berisi data penting. Saat migrasi di database produksi, backup terlebih dahulu.

### 2.5 Build aset (Vite)

```bash
npm run build
```

Aset panel admin (Tailwind + Vite) harus dibangun agar halaman tidak error *"Unable to locate file in Vite manifest"*. Untuk pengembangan dengan hot reload:

```bash
npm run dev
```

### 2.6 Jalankan server backend

```bash
php artisan serve --host=0.0.0.0 --port=8000
```

- `http://localhost:8000` untuk akses dari komputer.
- `--host=0.0.0.0` membuat server bisa diakses HP pada jaringan yang sama (gunakan IP LAN komputer, mis. `http://192.168.1.10:8000`).
- API tersedia di bawah prefix `/api`.

### 2.7 Akun admin dan halaman panel

Seeder membuat akun berikut:

| Field | Nilai |
| --- | --- |
| Email | `admin@gmail.com` |
| Password | `admin123` |
| Role | `admin` |

Halaman panel:

| URL | Keterangan |
| --- | --- |
| `/` | Form login admin |
| `/admin/dashboard` | Dasbor admin |
| `/admin/logActivity` | Log aktivitas |
| `/admin/feedback` | Masukan/feedback pengguna |

> Seeder memakai `updateOrCreate`, jadi menjalankan `php artisan db:seed` ulang akan mengembalikan password admin ke `admin123`. Ganti password ini sebelum dipakai di production.

---

## 3. Setup Frontend (Flutter)

Semua perintah di bagian ini dijalankan dari folder `frontend/`.

### 3.1 Unduh dependensi

```bash
cd frontend
flutter pub get
```

Pastikan versi Dart memenuhi `environment.sdk` di `pubspec.yaml` (saat ini `^3.13.3`). Jika `flutter pub get` gagal karena versi SDK, perbarui Flutter:

```bash
flutter upgrade
flutter doctor
```

### 3.2 Hubungkan aplikasi ke backend

Base URL API ditentukan otomatis:

- Android Emulator → `http://10.0.2.2:8000/api`
- Desktop/Web/iOS Simulator → `http://127.0.0.1:8000/api`

Untuk **HP Android fisik**, arahkan ke IP LAN komputer:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000/api
```

Nilainya juga bisa diubah dari menu pengaturan server di dalam aplikasi (disimpan di `SharedPreferences`). Alamat akan otomatis ditambah `/api` bila belum ada.

Pastikan:
1. Backend berjalan dengan `--host=0.0.0.0`.
2. HP dan komputer berada di jaringan yang sama.
3. Firewall mengizinkan port `8000`.

### 3.3 Jalankan aplikasi

```bash
flutter devices       # pastikan HP/emulator terdeteksi
flutter run
```

### 3.4 Build APK rilis

```bash
flutter build apk --release --split-per-abi
```

File installer tersedia di `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (khusus HP target arm64, sekitar 39 MB).

---

## 4. Menjalankan Test

### 4.1 Backend

Test backend memakai SQLite in-memory (`backend/phpunit.xml`), sehingga butuh ekstensi `pdo_sqlite` dan `sqlite3`. Ekstensi ini **tidak** dibutuhkan untuk menjalankan aplikasi sehari-hari.

**Aktifkan sekali di `php.ini`** (disarankan):

```ini
; Windows (contoh Laragon)
extension=pdo_sqlite
extension=sqlite3

; Linux: sudo apt install php8.3-sqlite3
```

Lalu jalankan:

```bash
cd backend
vendor/bin/phpunit
# atau
php artisan test
```

Jika ekstensi belum diaktifkan, di Windows bisa dipaksa per perintah:

```powershell
php -d extension=php_pdo_sqlite.dll -d extension=php_sqlite3.dll vendor\phpunit\phpunit\phpunit
```

Jalankan satu file/tes tertentu:

```bash
vendor/bin/phpunit tests/Feature/AdminFeedbackPageTest.php
vendor/bin/phpunit --filter=test_admin_can_view_feedback_with_statistics
```

> Test membutuhkan `APP_KEY`. Karena langkah [2.2](#22-buat-file-environment-dan-application-key) sudah membuat `.env`, test akan memakainya otomatis.

### 4.2 Frontend

```bash
cd frontend
flutter analyze
flutter test
```

Test widget berbasis waktu (mis. `test/speech/speech_back_navigation_widget_test.dart`) kadang gagal karena *"A Timer is still pending"* saat mesin sedang sibuk. Jalankan ulang file tersebut; ini bukan kegagalan setup.

---

## 5. Email OTP Lupa Password (Gmail SMTP)

Fitur lupa password mengirim kode OTP 6 digit ke email pengguna melalui Gmail SMTP.

1. Aktifkan **Verifikasi 2 Langkah** pada akun Google yang dipakai.
2. Buat **App Password 16 digit** di <https://myaccount.google.com/apppasswords>.
3. Isi konfigurasi berikut di `backend/.env`:

   ```env
   MAIL_MAILER=smtp
   MAIL_SCHEME=smtp
   MAIL_HOST=smtp.gmail.com
   MAIL_PORT=587
   MAIL_USERNAME=email_anda@gmail.com
   MAIL_PASSWORD=app_password_16_digit
   MAIL_FROM_ADDRESS=email_anda@gmail.com
   MAIL_FROM_NAME="EyeLens"
   MAIL_TIMEOUT=15

   OTP_EXPIRY_MINUTES=5
   OTP_RESEND_COOLDOWN_SECONDS=60
   OTP_MAX_ATTEMPTS=5
   OTP_RESET_TOKEN_TTL_MINUTES=15
   ```

4. Bersihkan cache konfigurasi:

   ```bash
   cd backend
   php artisan config:clear
   ```

5. Uji pengiriman email:

   ```bash
   php artisan mail:test email_anda@gmail.com
   ```

   Jika perintah ini berhasil, OTP juga akan terkirim. Jika gagal, pesan error SMTP ditampilkan langsung.

**Mode lokal tanpa SMTP:** set `MAIL_MAILER=log` di `.env`, lalu kode OTP akan tercatat di `backend/storage/logs/laravel.log`.

**Keamanan yang diterapkan:**
- OTP 6 digit hanya disimpan sebagai hash, berlaku **5 menit**, dan hangus setelah dipakai.
- Kirim ulang OTP dibatasi **60 detik** per email (HTTP 429 + `retry_after`).
- Maksimal **5 percobaan** verifikasi per kode.
- Reset token 64 karakter di-hash, berlaku 15 menit, dan hanya bisa dipakai sekali.
- Respons untuk email terdaftar dan tidak terdaftar dibuat seragam.
- Seluruh token Sanctum pengguna direvoke setelah password berhasil diubah.

**Endpoint API:**
- `POST /api/forgot-password`
- `POST /api/verify-reset-code`
- `POST /api/reset-password`

---

## 6. Setup Docker

Docker menjalankan PHP-FPM, nginx, MariaDB, dan phpMyAdmin. Konfigurasi aplikasi (termasuk SMTP/OTP) dibaca dari `backend/.env`, jadi buat file itu dulu (langkah [2.2](#22-buat-file-environment-dan-application-key)) sebelum menjalankan container.

### A. Menjalankan di komputer baru (pertama kali)

1. Pastikan Docker dan Docker Compose aktif.
2. Build dan jalankan seluruh container:

   ```bash
   docker-compose up -d --build
   ```

3. Inisialisasi database:

   ```bash
   docker-compose exec app php artisan migrate --seed
   ```

   Setelah selesai: API di `http://localhost:8000`, phpMyAdmin di `http://localhost:8080` (database di port host `3307`).

### B. Menjalankan sehari-hari

Jika volume data sudah terbentuk:

```bash
docker-compose up -d
```

Catatan:
- Folder `vendor` disimpan di Docker volume `eye_lens_vendor` (bukan bind mount Windows) agar request tidak lambat. Setelah mengubah dependensi PHP, jalankan `docker-compose exec app composer install`.
- Aset Vite (`public/build`) dibangun otomatis saat image Docker dibuat, jadi tidak perlu `npm run build` di host untuk mode Docker.

### C. Email OTP di Docker

1. Isi `MAIL_USERNAME` dan `MAIL_PASSWORD` di `backend/.env`.
2. Buat ulang container dan bersihkan cache:

   ```bash
   docker-compose up -d --force-recreate app
   docker exec eyelens_app php artisan config:clear
   ```

3. Verifikasi:

   ```bash
   docker exec eyelens_app php artisan mail:test email_anda@gmail.com
   ```

Tanpa SMTP: set `MAIL_MAILER=log`, jalankan `docker-compose up -d --force-recreate app`, lalu lihat `docker-compose logs -f app`.

### D. Mematikan layanan

```bash
docker-compose down
```

### E. Menjalankan offline / tanpa build ulang

1. Ekspor image dari komputer pengembang:

   ```bash
   docker save -o eyelens.tar eyelens:latest
   ```

2. Di komputer lain tanpa internet, salin `docker-compose.yml`, folder `backend/`, dan `eyelens.tar`, lalu:

   ```bash
   docker load -i eyelens.tar
   docker-compose up -d
   docker-compose exec app php artisan migrate --seed
   ```

---

## 7. Troubleshooting

| Gejala | Penyebab & solusi |
| --- | --- |
| `No application encryption key has been specified` | `.env` belum ada atau `APP_KEY` kosong. Jalankan `cp .env.example .env` lalu `php artisan key:generate`. |
| `Access denied for user ...` saat migrasi | Kredensial/DB di `.env` salah atau database belum dibuat. Ulangi [2.3](#23-siapkan-database-mysqlmariadb) dan cek `DB_*`. |
| `could not find driver` saat test backend | Ekstensi `pdo_sqlite`/`sqlite3` belum aktif. Lihat [4.1](#41-backend). |
| `Unable to locate file in Vite manifest` | Aset belum dibangun. Jalankan `npm run build` (atau `npm run dev`). |
| Perubahan `.env` tidak terbaca | `php artisan config:clear` (atau `php artisan optimize:clear`). |
| `Class ... not found` / autoload kacau | `composer install` lalu `composer dump-autoload`. |
| HP tidak bisa terhubung ke API | Jalankan backend dengan `--host=0.0.0.0`, pakai IP LAN lewat `--dart-define=API_BASE_URL=...`, dan buka port `8000` di firewall. |
| Migrasi gagal di database lama | Backup dulu, lalu jalankan `php artisan migrate`. Untuk mulai bersih: `php artisan migrate:fresh --seed` (menghapus data). |
| Test widget Flutter gagal karena timer | Flaky timing; jalankan ulang `flutter test` untuk file tersebut. |

---

## Pengembang

EyeLens.
