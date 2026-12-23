#!/bin/bash

# Memuat konfigurasi dan fungsi CGI bersama.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/config.sh"

cgi_header

# Membatasi aksi pembukaan sesi ke metode POST.
if [ "${REQUEST_METHOD:-}" != "POST" ]; then
    printf 'ERROR|Permintaan buka sesi harus menggunakan POST.\n'
    exit 0
fi

# Membaca data formulir untuk nama dan batas waktu sesi.
if ! read_cgi_input; then
    printf 'ERROR|Format atau ukuran permintaan tidak valid.\n'
    exit 0
fi

SESSION_NAME=$(cgi_param "nama_sesi")
START_TIME=$(cgi_param "jam_mulai")
END_TIME=$(cgi_param "jam_selesai")

# Memastikan nama sesi terisi, pendek, dan aman untuk respons pipe.
if [ -z "$SESSION_NAME" ]; then
    printf 'ERROR|Nama sesi wajib diisi.\n'
    exit 0
fi
if [ "${#SESSION_NAME}" -gt 100 ]; then
    printf 'ERROR|Nama sesi maksimal 100 karakter.\n'
    exit 0
fi
if printf '%s' "$SESSION_NAME" | grep -q '[|[:cntrl:]]'; then
    printf 'ERROR|Nama sesi tidak boleh mengandung pipe atau karakter kontrol.\n'
    exit 0
fi

# Memastikan format jam HH:MM dan nilainya berada dalam rentang satu hari.
valid_time() {
    local value="$1"
    local hour
    local minute

    case "$value" in
        [0-9][0-9]:[0-9][0-9]) ;;
        *) return 1 ;;
    esac

    hour="${value%%:*}"
    minute="${value#*:}"
    if [ "$hour" -gt 23 ] || [ "$minute" -gt 59 ]; then
        return 1
    fi
    return 0
}

if ! valid_time "$START_TIME" || ! valid_time "$END_TIME"; then
    printf 'ERROR|Jam harus menggunakan format HH:MM yang valid.\n'
    exit 0
fi

# Sesi harus selesai setelah waktu mulai pada hari yang sama.
START_HHMM="${START_TIME/:/}"
END_HHMM="${END_TIME/:/}"
if [ "$START_HHMM" -ge "$END_HHMM" ]; then
    printf 'ERROR|Jam selesai harus setelah jam mulai.\n'
    exit 0
fi

# Menutup sesi lama dan membuat sesi baru dalam satu transaksi database.
SAFE_SESSION_NAME=$(sql_escape "$SESSION_NAME")
QUERY="START TRANSACTION; UPDATE sesi_absen SET status = 'tutup' WHERE status = 'aktif'; INSERT INTO sesi_absen (nama_sesi, tanggal, jam_mulai, jam_selesai, status) VALUES ('$SAFE_SESSION_NAME', CURDATE(), '$START_TIME:00', '$END_TIME:00', 'aktif'); COMMIT;"

if db_query "$QUERY" >/dev/null; then
    printf 'OK|Sesi absen berhasil dibuka.\n'
else
    printf 'ERROR|Sesi gagal dibuka; periksa koneksi dan tabel database.\n'
fi
