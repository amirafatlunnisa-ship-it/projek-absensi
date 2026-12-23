#!/bin/bash

# Memuat konfigurasi dan fungsi CGI bersama.
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/config.sh"

cgi_header

# Daftar akun pending hanya boleh diminta melalui GET.
if [ "${REQUEST_METHOD:-}" != "GET" ]; then
    printf 'ERROR|Daftar akun pending harus diminta dengan GET.\n'
    exit 0
fi

# Mengambil ID dan username tanpa pernah mengirim password ke browser.
QUERY="SELECT CONCAT_WS('|', id, username) FROM users WHERE role = 'user' AND status = 'pending' ORDER BY username;"
if ! PENDING_ROWS=$(db_query "$QUERY"); then
    printf 'ERROR|Database tidak dapat mengambil pendaftaran pending.\n'
    exit 0
fi

# Mengirim setiap akun sebagai satu baris ID|username.
while IFS= read -r ROW; do
    if [ -n "$ROW" ]; then
        printf '%s\n' "$ROW"
    fi
done <<EOF
$PENDING_ROWS
EOF
