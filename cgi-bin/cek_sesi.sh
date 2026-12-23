#!/bin/bash

# Memuat konfigurasi dan fungsi CGI bersama.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/config.sh"

cgi_header

# Memastikan permintaan dapat dibaca sebelum mengakses database.
if ! read_cgi_input; then
    printf 'ERROR|Format atau ukuran permintaan tidak valid.\n'
    exit 0
fi

# Mengambil sesi aktif untuk tanggal server hari ini.
TODAY=$(date '+%Y-%m-%d')
SAFE_TODAY=$(sql_escape "$TODAY")
QUERY="SELECT CONCAT_WS('|', id, nama_sesi, DATE_FORMAT(tanggal, '%Y-%m-%d'), DATE_FORMAT(jam_mulai, '%H:%i'), DATE_FORMAT(jam_selesai, '%H:%i')) FROM sesi_absen WHERE status = 'aktif' AND tanggal = '$SAFE_TODAY' ORDER BY id DESC LIMIT 1;"

if ! SESSION_ROW=$(db_query "$QUERY"); then
    printf 'ERROR|Database tidak dapat diakses.\n'
    exit 0
fi

if [ -z "$SESSION_ROW" ]; then
    printf 'TIDAK_AKTIF|Tidak ada sesi aktif hari ini.\n'
    exit 0
fi

# Memisahkan data sesi untuk membandingkan jam server dengan batas sesi.
IFS='|' read -r SESSION_ID SESSION_NAME SESSION_DATE START_TIME END_TIME <<EOF
$SESSION_ROW
EOF

NOW_HHMM=$(date '+%H%M')
START_HHMM="${START_TIME/:/}"
END_HHMM="${END_TIME/:/}"

# Menandai apakah absensi belum dimulai, masih dibuka, atau sudah berakhir.
if [ "$NOW_HHMM" -lt "$START_HHMM" ]; then
    TIME_STATUS="BELUM_MULAI"
elif [ "$NOW_HHMM" -gt "$END_HHMM" ]; then
    TIME_STATUS="WAKTU_HABIS"
else
    TIME_STATUS="BOLEH_ABSEN"
fi

printf 'AKTIF|%s|%s|%s|%s|%s|%s\n' \
    "$SESSION_ID" "$SESSION_NAME" "$SESSION_DATE" \
    "$START_TIME" "$END_TIME" "$TIME_STATUS"
