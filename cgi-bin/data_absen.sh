#!/bin/bash

# Memuat konfigurasi dan fungsi CGI bersama.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/config.sh"

cgi_header

# Membaca ID sesi yang daftar absensinya akan ditampilkan.
if ! read_cgi_input; then
    printf 'ERROR|Format atau ukuran permintaan tidak valid.\n'
    exit 0
fi

SESSION_ID=$(cgi_param "sesi_id")
case "$SESSION_ID" in
    ''|*[!0-9]*)
        printf 'ERROR|ID sesi tidak valid.\n'
        exit 0
        ;;
esac
if [ "${#SESSION_ID}" -gt 10 ] || [ "$SESSION_ID" -eq 0 ] || [ "$SESSION_ID" -gt 4294967295 ]; then
    printf 'ERROR|ID sesi tidak valid.\n'
    exit 0
fi

# Mengambil username, waktu, latitude, dan longitude dalam format pipe.
QUERY="SELECT CONCAT_WS('|', pengguna.username, DATE_FORMAT(absen.waktu_absen, '%Y-%m-%d %H:%i:%s'), CAST(absen.latitude AS CHAR), CAST(absen.longitude AS CHAR)) FROM absensi AS absen JOIN users AS pengguna ON pengguna.id = absen.user_id WHERE absen.sesi_id = $SESSION_ID ORDER BY absen.waktu_absen ASC;"
if ! ATTENDANCE_ROWS=$(db_query "$QUERY"); then
    printf 'ERROR|Database tidak dapat mengambil daftar absensi.\n'
    exit 0
fi

# Menampilkan setiap baris hasil tanpa mengubah format pipe.
while IFS= read -r ROW; do
    if [ -n "$ROW" ]; then
        printf '%s\n' "$ROW"
    fi
done <<EOF
$ATTENDANCE_ROWS
EOF
