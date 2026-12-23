-- Tambahkan status akun untuk database yang sudah dibuat sebelumnya.
USE absensi_db;

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS status ENUM('pending', 'aktif') NOT NULL DEFAULT 'pending';

-- Akun contoh yang sudah tersedia tetap dapat login setelah migrasi.
UPDATE users
SET status = 'aktif'
WHERE username IN ('admin', 'user1', 'user2');
