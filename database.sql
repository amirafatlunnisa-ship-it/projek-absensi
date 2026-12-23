-- Membuat database dan akun lokal untuk aplikasi absensi.
CREATE DATABASE IF NOT EXISTS absensi_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

CREATE USER IF NOT EXISTS 'amira'@'localhost' IDENTIFIED BY 'yusnidar';
ALTER USER 'amira'@'localhost' IDENTIFIED BY 'yusnidar';
GRANT ALL PRIVILEGES ON absensi_db.* TO 'amira'@'localhost';

USE absensi_db;

-- Menyimpan akun admin dan pengguna aplikasi.
CREATE TABLE IF NOT EXISTS users (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    username VARCHAR(50) NOT NULL,
    `password` VARCHAR(255) NOT NULL,
    role ENUM('admin', 'user') NOT NULL,
    status ENUM('pending', 'aktif') NOT NULL DEFAULT 'pending',
    PRIMARY KEY (id),
    UNIQUE KEY uq_users_username (username)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Menyimpan sesi absensi beserta tanggal dan rentang waktunya.
CREATE TABLE IF NOT EXISTS sesi_absen (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    nama_sesi VARCHAR(100) NOT NULL,
    tanggal DATE NOT NULL,
    jam_mulai TIME NOT NULL,
    jam_selesai TIME NOT NULL,
    status ENUM('aktif', 'tutup') NOT NULL DEFAULT 'aktif',
    PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Menyimpan satu catatan absensi per pengguna pada setiap sesi.
CREATE TABLE IF NOT EXISTS absensi (
    id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    sesi_id INT UNSIGNED NOT NULL,
    user_id INT UNSIGNED NOT NULL,
    waktu_absen DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_absensi_sesi_user (sesi_id, user_id),
    CONSTRAINT fk_absensi_sesi
        FOREIGN KEY (sesi_id) REFERENCES sesi_absen (id)
        ON DELETE CASCADE,
    CONSTRAINT fk_absensi_user
        FOREIGN KEY (user_id) REFERENCES users (id)
        ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Akun contoh untuk pengujian lokal; kata sandi disimpan teks biasa.
INSERT INTO users (id, username, `password`, role, status) VALUES
    (1, 'admin', 'admin123', 'admin', 'aktif'),
    (2, 'user1', 'user123', 'user', 'aktif'),
    (3, 'user2', 'user123', 'user', 'aktif');
