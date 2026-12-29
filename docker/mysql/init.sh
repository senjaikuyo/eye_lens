#!/bin/sh
# Inisialisasi hak akses database EyeLens (PBL-TRPL308).
# Dijalankan otomatis oleh kontainer MariaDB saat volume database masih kosong.
# Kata sandi dibaca dari environment, tidak ditulis di berkas ini.
# Jangan tambahkan "set -u": skrip ini bisa di-source oleh entrypoint MariaDB.

: "${DB_AUDITOR_PASSWORD:?DB_AUDITOR_PASSWORD belum diisi}"
: "${DB_BACKUP_PASSWORD:?DB_BACKUP_PASSWORD belum diisi}"

mariadb -uroot -p"$MYSQL_ROOT_PASSWORD" <<SQL
-- 1. Hak operasional Laravel (eyelens_app)
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, DROP, ALTER, INDEX, REFERENCES, CREATE VIEW, SHOW VIEW, TRIGGER, LOCK TABLES
ON db_eyelens.* TO 'eyelens_app'@'%';

-- 2. Auditor: hanya membaca log aktivitas dan view profil publik.
-- Hak per tabel butuh tabelnya sudah ada, jadi diberikan setelah migrasi (lihat README).
CREATE USER IF NOT EXISTS 'eyelens_auditor'@'%' IDENTIFIED BY '${DB_AUDITOR_PASSWORD}';

-- 3. Backup: hanya membaca skema dan tabel untuk mariadb-dump
CREATE USER IF NOT EXISTS 'eyelens_backup'@'%' IDENTIFIED BY '${DB_BACKUP_PASSWORD}';
GRANT SELECT, SHOW VIEW, TRIGGER, LOCK TABLES ON db_eyelens.* TO 'eyelens_backup'@'%';

-- 4. Bersihkan akun anonim dan database pengujian bawaan
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;

FLUSH PRIVILEGES;
SQL
