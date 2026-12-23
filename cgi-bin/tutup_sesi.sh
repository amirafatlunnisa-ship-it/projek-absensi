#!/bin/bash

# Memuat konfigurasi dan fungsi CGI bersama.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/config.sh"

cgi_header

# Menolak metode selain POST untuk aksi perubahan status sesi.
if [ "${REQUEST_METHOD:-}" != "POST" ]; then
    printf 'ERROR|Permintaan tutup sesi harus menggunakan POST.\n'
    exit 0
fi

# Menutup sesi aktif dan membaca jumlah baris yang berubah.
QUERY="UPDATE sesi_absen SET status = 'tutup' WHERE status = 'aktif'; SELECT ROW_COUNT();"
if ! UPDATED_ROWS=$(db_query "$QUERY"); then
    printf 'ERROR|Database tidak dapat diakses.\n'
    exit 0
fi

if [ "$UPDATED_ROWS" -gt 0 ] 2>/dev/null; then
    printf 'OK|Sesi absen berhasil ditutup.\n'
else
    printf 'ERROR|Tidak ada sesi aktif untuk ditutup.\n'
fi
