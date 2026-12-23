#!/bin/bash

# Memuat konfigurasi dan fungsi CGI bersama.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/config.sh"

cgi_header

# Persetujuan akun hanya menerima POST.
if [ "${REQUEST_METHOD:-}" != "POST" ]; then
    printf 'ERROR|Persetujuan akun harus menggunakan POST.\n'
    exit 0
fi
if ! read_cgi_input; then
    printf 'ERROR|Format atau ukuran permintaan tidak valid.\n'
    exit 0
fi

TARGET_USER_ID=$(cgi_param "user_id")
ADMIN_USERNAME=$(cgi_param "admin_username")
ADMIN_PASSWORD=$(cgi_param "admin_password")

# Memvalidasi ID target dan kredensial admin sebelum mengubah status akun.
case "$TARGET_USER_ID" in
    ''|*[!0-9]*)
        printf 'ERROR|ID akun tidak valid.\n'
        exit 0
        ;;
esac
if [ "${#TARGET_USER_ID}" -gt 10 ] || [ "$TARGET_USER_ID" -eq 0 ] || [ "$TARGET_USER_ID" -gt 4294967295 ]; then
    printf 'ERROR|ID akun tidak valid.\n'
    exit 0
fi
if [ -z "$ADMIN_USERNAME" ] || [ -z "$ADMIN_PASSWORD" ]; then
    printf 'ERROR|Konfirmasi username dan password admin diperlukan.\n'
    exit 0
fi
if [ "${#ADMIN_USERNAME}" -gt 50 ] || [ "${#ADMIN_PASSWORD}" -gt 255 ]; then
    printf 'ERROR|Kredensial admin tidak valid.\n'
    exit 0
fi

SAFE_ADMIN_USERNAME=$(sql_escape "$ADMIN_USERNAME")
SAFE_ADMIN_PASSWORD=$(sql_escape "$ADMIN_PASSWORD")
ADMIN_QUERY="SELECT id FROM users WHERE username = '$SAFE_ADMIN_USERNAME' AND \`password\` = '$SAFE_ADMIN_PASSWORD' AND role = 'admin' AND status = 'aktif' LIMIT 1;"
if ! ADMIN_ID=$(db_query "$ADMIN_QUERY"); then
    printf 'ERROR|Database tidak dapat memverifikasi admin.\n'
    exit 0
fi
case "$ADMIN_ID" in
    ''|*[!0-9]*)
        printf 'ERROR|Konfirmasi admin gagal.\n'
        exit 0
        ;;
esac

# Hanya akun ber-role user yang masih pending dapat diaktifkan.
UPDATE_QUERY="UPDATE users SET status = 'aktif' WHERE id = $TARGET_USER_ID AND role = 'user' AND status = 'pending'; SELECT ROW_COUNT();"
if ! UPDATED_ROWS=$(db_query "$UPDATE_QUERY"); then
    printf 'ERROR|Database gagal mengaktifkan akun.\n'
    exit 0
fi

if [ "$UPDATED_ROWS" -gt 0 ] 2>/dev/null; then
    printf 'OK|Akun user berhasil diaktifkan.\n'
else
    printf 'ERROR|Akun tidak ditemukan, bukan user, atau sudah diproses.\n'
fi
