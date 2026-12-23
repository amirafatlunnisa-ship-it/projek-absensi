#!/usr/bin/env bash
set -euo pipefail

mariadb \
  --host=localhost \
  --user=amira \
  --password \
  --batch \
  --skip-column-names \
  --execute="SELECT CONCAT('Koneksi berhasil ke MariaDB ', VERSION(), ' sebagai ', CURRENT_USER());"
