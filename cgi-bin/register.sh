#!/bin/bash

# Memuat konfigurasi dan fungsi CGI bersama.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/config.sh"

cgi_header

# Pendaftaran akun hanya diperbolehkan melalui POST.
if [ "${REQUEST_METHOD:-}" != "POST" ]; then
    printf 'ERROR|Pendaftaran harus menggunakan POST.\n'
    exit 0
fi

if ! read_cgi_input; then
    printf 'ERROR|Format atau ukuran permintaan tidak valid.\n'
    exit 0
fi

REGISTER_USERNAME=$(cgi_param "username")
REGISTER_PASSWORD=$(cgi_param "password")

# Nama akun dibatasi agar aman untuk format respons dan tabel pengguna.
if [ "${#REGISTER_USERNAME}" -lt 3 ] || [ "${#REGISTER_USERNAME}" -gt 50 ]; then
    printf 'ERROR|Username harus berisi 3 sampai 50 karakter.\n'
    exit 0
fi
case "$REGISTER_USERNAME" in
    *[!A-Za-z0-9._-]*)
        printf 'ERROR|Username hanya boleh memakai huruf, angka, titik, garis bawah, dan tanda hubung.\n'
        exit 0
        ;;
esac

# Password pendaftaran memiliki batas minimum dan maksimum.
if [ "${#REGISTER_PASSWORD}" -lt 6 ] || [ "${#REGISTER_PASSWORD}" -gt 255 ]; then
    printf 'ERROR|Password harus berisi 6 sampai 255 karakter.\n'
    exit 0
fi

# Role tidak diterima dari formulir; setiap pendaftar selalu menjadi user pending.
SAFE_USERNAME=$(sql_escape "$REGISTER_USERNAME")
SAFE_PASSWORD=$(sql_escape "$REGISTER_PASSWORD")
EXISTING_QUERY="SELECT id FROM users WHERE username = '$SAFE_USERNAME' LIMIT 1;"
if ! EXISTING_ID=$(db_query "$EXISTING_QUERY"); then
    printf 'ERROR|Database tidak dapat memeriksa username.\n'
    exit 0
fi
if [ -n "$EXISTING_ID" ]; then
    printf 'ERROR|Username sudah terdaftar.\n'
    exit 0
fi

# Akun baru selalu disimpan sebagai user dan menunggu persetujuan admin.
INSERT_QUERY="INSERT INTO users (username, \`password\`, role, status) VALUES ('$SAFE_USERNAME', '$SAFE_PASSWORD', 'user', 'pending'); SELECT ROW_COUNT();"
if ! INSERTED_ROWS=$(db_query "$INSERT_QUERY"); then
    printf 'ERROR|Pendaftaran gagal disimpan; username mungkin sudah terdaftar.\n'
    exit 0
fi

if [ "$INSERTED_ROWS" -gt 0 ] 2>/dev/null; then
    printf 'OK|Pendaftaran berhasil. Akun menunggu persetujuan admin.\n'
else
    printf 'ERROR|Pendaftaran gagal disimpan.\n'
fi
