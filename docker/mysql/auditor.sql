-- Hak baca akun auditor. Jalankan sekali setelah "php artisan migrate",
-- karena hak per tabel butuh tabel dan view-nya sudah ada.
GRANT SELECT ON db_eyelens.audit_log TO 'eyelens_auditor'@'%';
GRANT SELECT ON db_eyelens.v_public_users TO 'eyelens_auditor'@'%';
