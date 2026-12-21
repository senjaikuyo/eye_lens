-- Jalankan setelah `php artisan migrate` pada inisialisasi database baru.
-- Memberikan akses baca auditor hanya pada objek audit yang sudah dibuat migration.
GRANT SELECT ON db_eyelens.audit_log TO 'eyelens_auditor'@'172.18.0.%';
GRANT SELECT ON db_eyelens.v_public_users TO 'eyelens_auditor'@'172.18.0.%';
FLUSH PRIVILEGES;
