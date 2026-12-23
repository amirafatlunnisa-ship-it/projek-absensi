#!/bin/bash

# Konfigurasi koneksi MariaDB untuk seluruh skrip CGI.
DB_HOST="localhost"
DB_NAME="absensi_db"
DB_USER="amira"
DB_PASSWORD="yusnidar"
CGI_INPUT=""

# Mengirim header agar respons CGI dibaca sebagai teks biasa.
cgi_header() {
    printf 'Content-Type: text/plain; charset=utf-8\r\n'
    printf 'Cache-Control: no-store\r\n\r\n'
}

# Membaca data formulir POST atau parameter URL GET dengan batas ukuran.
read_cgi_input() {
    case "${REQUEST_METHOD:-}" in
        POST)
            case "${CONTENT_LENGTH:-}" in
                ''|*[!0-9]*) return 1 ;;
            esac
            if [ "$CONTENT_LENGTH" -gt 8192 ]; then
                return 1
            fi
            case "${CONTENT_TYPE:-}" in
                application/x-www-form-urlencoded*) ;;
                *) return 1 ;;
            esac
            IFS= read -r -N "$CONTENT_LENGTH" CGI_INPUT || true
            ;;
        GET)
            CGI_INPUT="${QUERY_STRING:-}"
            if [ "${#CGI_INPUT}" -gt 8192 ]; then
                return 1
            fi
            ;;
        *)
            return 1
            ;;
    esac
    return 0
}

# Mengubah format URL-encoded, termasuk tanda plus dan karakter %HH.
url_decode() {
    local encoded="$1"
    encoded="${encoded//+/ }"
    encoded=$(printf '%s' "$encoded" | sed 's/\\/\\\\/g; s/%/\\x/g')
    printf '%b' "$encoded"
}

# Mengambil nilai parameter berdasarkan nama dari data formulir.
cgi_param() {
    local wanted_name="$1"
    printf '%s\n' "$CGI_INPUT" | tr '&' '\n' | while IFS='=' read -r key value; do
        key=$(url_decode "$key")
        if [ "$key" = "$wanted_name" ]; then
            url_decode "$value"
            break
        fi
    done
}

# Menggandakan karakter khusus agar nilai aman saat dipakai dalam SQL.
sql_escape() {
    local value="$1"
    value="${value//\\/\\\\}"
    value="${value//\'/\'\'}"
    printf '%s' "$value"
}

# Menjalankan query dengan kredensial database lokal aplikasi.
db_query() {
    mariadb \
        --host="$DB_HOST" \
        --user="$DB_USER" \
        --password="$DB_PASSWORD" \
        --database="$DB_NAME" \
        --batch \
        --skip-column-names \
        --raw \
        --execute="$1"
}
