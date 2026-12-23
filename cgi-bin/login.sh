#!/bin/bash

# Memuat fungsi umum dari folder skrip ini.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/config.sh"

cgi_header

# Memastikan permintaan berisi formulir yang bisa dibaca.
if ! read_cgi_input; then
    printf 'ERROR|Format atau ukuran permintaan tidak valid.\n'
    exit 0
fi

LOGIN_USERNAME=$(cgi_param "username")
LOGIN_PASSWORD=$(cgi_param "password")

# Menolak data kosong dan nilai yang melampaui ukuran kolom database.
if [ -z "$LOGIN_USERNAME" ] || [ -z "$LOGIN_PASSWORD" ]; then
    printf 'ERROR|Username dan password wajib diisi.\n'
    exit 0
fi
if [ "${#LOGIN_USERNAME}" -gt 50 ] || [ "${#LOGIN_PASSWORD}" -gt 255 ]; then
    printf 'ERROR|Username atau password terlalu panjang.\n'
    exit 0
fi

# Memeriksa kredensial dan status aktivasi tanpa mengirim password ke browser.
SAFE_USERNAME=$(sql_escape "$LOGIN_USERNAME")
SAFE_PASSWORD=$(sql_escape "$LOGIN_PASSWORD")
QUERY="SELECT CONCAT_WS('|', role, status) FROM users WHERE username = '$SAFE_USERNAME' AND \`password\` = '$SAFE_PASSWORD' LIMIT 1;"

if ! USER_RESULT=$(db_query "$QUERY"); then
    printf 'ERROR|Database tidak dapat diakses.\n'
    exit 0
fi

IFS='|' read -r USER_ROLE USER_STATUS <<EOF
$USER_RESULT
EOF

if [ "$USER_STATUS" = "pending" ]; then
    printf 'ERROR|Akun menunggu persetujuan admin.\n'
elif [ "$USER_STATUS" != "aktif" ]; then
    printf 'ERROR|Username atau password salah.\n'
elif [ "$USER_ROLE" = "admin" ] || [ "$USER_ROLE" = "user" ]; then
    printf 'OK|%s\n' "$USER_ROLE"
else
    printf 'ERROR|Username atau password salah.\n'
fi
