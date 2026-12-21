-- Inisialisasi akun dan least privilege database EyeLens.
-- File ini otomatis dieksekusi MariaDB Docker saat volume data pertama kali dibuat.
-- Host 172.18.0.% mengikuti subnet jaringan Docker aktual; sesuaikan bila subnet berubah.
-- Grant SELECT auditor untuk tabel/view audit dijalankan setelah migration melalui
-- docker/mysql/post-migrate-grants.sql.
-- root@'%' disediakan oleh entrypoint MariaDB melalui MARIADB_ROOT_HOST=% di
-- docker-compose.yml dengan ALL PRIVILEGES ON *.* dan GRANT OPTION.

-- 1. Akun runtime Laravel: ALL PRIVILEGES pada db_eyelens.* tanpa GRANT OPTION.
CREATE USER IF NOT EXISTS 'eyelens_app'@'172.18.0.%' IDENTIFIED BY 'eyelens123';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'eyelens_app'@'172.18.0.%';
GRANT ALL PRIVILEGES ON db_eyelens.* TO 'eyelens_app'@'172.18.0.%';

-- 2. Akun migration: DDL dan DML untuk proses migrate, bukan untuk runtime.
CREATE USER IF NOT EXISTS 'eyelens_migrator'@'172.18.0.%' IDENTIFIED BY 'zyQr3f2folrK7NH_bdM50slKfPsrYpWH';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'eyelens_migrator'@'172.18.0.%';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, DROP, ALTER, INDEX, REFERENCES, CREATE VIEW, SHOW VIEW, TRIGGER ON db_eyelens.* TO 'eyelens_migrator'@'172.18.0.%';

-- 3. Akun auditor: SELECT tabel/view audit diberikan setelah migration.
CREATE USER IF NOT EXISTS 'eyelens_auditor'@'172.18.0.%' IDENTIFIED BY 'Py3RW7_mByfb7UGEnYlPaEdykJlG3JPI';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'eyelens_auditor'@'172.18.0.%';

-- 4. Akun backup: minimum untuk mariadb-dump lokal di container database.
CREATE USER IF NOT EXISTS 'eyelens_backup'@'localhost' IDENTIFIED BY 'WQjEe9-CDX5kxbhPjvy4cODR7A_MB61h';
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'eyelens_backup'@'localhost';
GRANT SELECT, SHOW VIEW, TRIGGER, LOCK TABLES ON db_eyelens.* TO 'eyelens_backup'@'localhost';

-- 5. Hapus akun wildcard lama agar hanya akun dengan host terbatas yang aktif.
-- root@'%' sengaja dipertahankan sebagai akun administrasi awal.
DROP USER IF EXISTS 'eyelens_app'@'%';
DROP USER IF EXISTS 'eyelens_auditor'@'%';
DROP USER IF EXISTS 'eyelens_backup'@'%';

-- 6. Bersihkan akun anonim dan database pengujian default.
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;

FLUSH PRIVILEGES;
