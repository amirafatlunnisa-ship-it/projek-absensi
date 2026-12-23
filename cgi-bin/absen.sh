#!/bin/bash

# Memuat konfigurasi dan fungsi CGI bersama.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/config.sh"

cgi_header

# Absensi hanya menerima data melalui POST.
if [ "${REQUEST_METHOD:-}" != "POST" ]; then
    printf 'ERROR|Permintaan absen harus menggunakan POST.\n'
    exit 0
fi

# Membaca username dan koordinat dari formulir.
if ! read_cgi_input; then
    printf 'ERROR|Format atau ukuran permintaan tidak valid.\n'
    exit 0
fi

USERNAME=$(cgi_param "username")
LATITUDE=$(cgi_param "latitude")
LONGITUDE=$(cgi_param "longitude")

# Memastikan semua data tersedia sebelum mengakses database.
if [ -z "$USERNAME" ] || [ -z "$LATITUDE" ] || [ -z "$LONGITUDE" ]; then
    printf 'ERROR|Username, latitude, dan longitude wajib diisi.\n'
    exit 0
fi
if [ "${#USERNAME}" -gt 50 ] || [ "${#LATITUDE}" -gt 13 ] || [ "${#LONGITUDE}" -gt 13 ]; then
    printf 'ERROR|Username atau koordinat terlalu panjang.\n'
    exit 0
fi

# Memastikan koordinat memiliki format angka desimal GPS.
if [[ ! "$LATITUDE" =~ ^-?[0-9]+([.][0-9]{1,8})?$ ]] || \
   [[ ! "$LONGITUDE" =~ ^-?[0-9]+([.][0-9]{1,8})?$ ]]; then
    printf 'ERROR|Koordinat GPS harus berupa angka desimal yang valid.\n'
    exit 0
fi

SAFE_USERNAME=$(sql_escape "$USERNAME")
SAFE_LATITUDE=$(sql_escape "$LATITUDE")
SAFE_LONGITUDE=$(sql_escape "$LONGITUDE")

# Memastikan koordinat berada dalam rentang geografis yang benar.
COORDINATE_CHECK="SELECT IF(CAST('$SAFE_LATITUDE' AS DECIMAL(10,8)) BETWEEN -90 AND 90 AND CAST('$SAFE_LONGITUDE' AS DECIMAL(11,8)) BETWEEN -180 AND 180, 1, 0);"
if ! COORDINATES_VALID=$(db_query "$COORDINATE_CHECK"); then
    printf 'ERROR|Database tidak dapat memvalidasi koordinat.\n'
    exit 0
fi
if [ "$COORDINATES_VALID" != "1" ]; then
    printf 'ERROR|Latitude harus antara -90 dan 90, longitude antara -180 dan 180.\n'
    exit 0
fi

# Mencari akun pengguna dan menolak akun admin untuk melakukan absensi.
USER_QUERY="SELECT id FROM users WHERE username = '$SAFE_USERNAME' AND role = 'user' LIMIT 1;"
if ! USER_ID=$(db_query "$USER_QUERY"); then
    printf 'ERROR|Database tidak dapat memeriksa akun pengguna.\n'
    exit 0
fi
case "$USER_ID" in
    ''|*[!0-9]*)
        printf 'ERROR|Akun pengguna tidak ditemukan.\n'
        exit 0
        ;;
esac

# Mengambil sesi aktif hari ini dan waktu saat ini dari server MariaDB.
SESSION_QUERY="SELECT CONCAT_WS('|', id, nama_sesi, DATE_FORMAT(tanggal, '%Y-%m-%d'), DATE_FORMAT(jam_mulai, '%H:%i'), DATE_FORMAT(jam_selesai, '%H:%i'), DATE_FORMAT(NOW(), '%H%i')) FROM sesi_absen WHERE status = 'aktif' AND tanggal = CURDATE() ORDER BY id DESC LIMIT 1;"
if ! SESSION_ROW=$(db_query "$SESSION_QUERY"); then
    printf 'ERROR|Database tidak dapat memeriksa sesi absen.\n'
    exit 0
fi
if [ -z "$SESSION_ROW" ]; then
    printf 'ERROR|Tidak ada sesi absen aktif hari ini.\n'
    exit 0
fi

# Membandingkan waktu server dengan batas sesi dalam format HHMM integer.
IFS='|' read -r SESSION_ID SESSION_NAME SESSION_DATE START_TIME END_TIME NOW_HHMM <<EOF
$SESSION_ROW
EOF

case "$SESSION_ID" in
    ''|*[!0-9]*)
        printf 'ERROR|Data sesi tidak valid.\n'
        exit 0
        ;;
esac

START_HHMM="${START_TIME/:/}"
END_HHMM="${END_TIME/:/}"
if [ "$NOW_HHMM" -lt "$START_HHMM" ]; then
    printf 'ERROR|Waktu absen belum dimulai.\n'
    exit 0
elif [ "$NOW_HHMM" -gt "$END_HHMM" ]; then
    printf 'ERROR|Waktu absen sesi ini sudah berakhir.\n'
    exit 0
fi

# Memeriksa apakah pengguna telah absen pada sesi aktif ini.
EXISTING_QUERY="SELECT id FROM absensi WHERE sesi_id = $SESSION_ID AND user_id = $USER_ID LIMIT 1;"
if ! EXISTING_ID=$(db_query "$EXISTING_QUERY"); then
    printf 'ERROR|Database tidak dapat memeriksa riwayat absensi.\n'
    exit 0
fi
if [ -n "$EXISTING_ID" ]; then
    printf 'ERROR|Anda sudah absen pada sesi ini.\n'
    exit 0
fi

# Menyimpan absensi hanya jika sesi masih aktif dan waktu masih berlaku.
INSERT_QUERY="INSERT INTO absensi (sesi_id, user_id, latitude, longitude) SELECT sesi.id, pengguna.id, '$SAFE_LATITUDE', '$SAFE_LONGITUDE' FROM sesi_absen AS sesi JOIN users AS pengguna ON pengguna.id = $USER_ID WHERE sesi.id = $SESSION_ID AND sesi.status = 'aktif' AND sesi.tanggal = CURDATE() AND CURTIME() BETWEEN sesi.jam_mulai AND sesi.jam_selesai AND NOT EXISTS (SELECT 1 FROM absensi AS tercatat WHERE tercatat.sesi_id = sesi.id AND tercatat.user_id = pengguna.id); SELECT ROW_COUNT();"
if ! INSERTED_ROWS=$(db_query "$INSERT_QUERY"); then
    printf 'ERROR|Absensi gagal disimpan; sesi mungkin berubah atau absensi sudah tercatat.\n'
    exit 0
fi

if [ "$INSERTED_ROWS" -gt 0 ] 2>/dev/null; then
    printf 'OK|Absensi berhasil.|%s|%s\n' "$LATITUDE" "$LONGITUDE"
else
    printf 'ERROR|Sesi berubah, waktu absen berakhir, atau Anda sudah absen.\n'
fi
