#!/bin/bash

git config --global --add safe.directory '*'
printf '[client]\nskip-ssl\n' > "${HOME}/.my.cnf"
export PATH="${NVM_DIR}/versions/node/v${NODE_VERSION_DEVELOP}/bin/:${PATH}"

BENCH_PATH="/home/frappe/frappe-bench"

# Bench sudah ada dan lengkap â€” langsung start
if [ -d "${BENCH_PATH}/apps/frappe" ] && [ -f "${BENCH_PATH}/sites/common_site_config.json" ]; then
    echo "[INIT] Bench already exists, starting..."
    cd frappe-bench
    bench start
    exit 0
fi

# Partial bench â€” hapus dan mulai ulang
if [ -d "${BENCH_PATH}" ]; then
    echo "[INIT] Removing partial bench..."
    rm -rf "${BENCH_PATH}"
fi

echo "[INIT] First-time setup â€” this will take 15-20 minutes..."
set -e

bench init --skip-redis-config-generation frappe-bench

cd frappe-bench

bench set-mariadb-host mariadb
bench set-redis-cache-host redis://redis:6379
bench set-redis-queue-host redis://redis:6379
bench set-redis-socketio-host redis://redis:6379

sed -i '/redis/d' ./Procfile
sed -i '/watch/d' ./Procfile
sed -i 's/bench serve /bench serve --host 0.0.0.0 /' ./Procfile

echo "[INIT] Installing apps..."
bench get-app payments
bench get-app file:///workspace/lms-source

echo "[INIT] Creating site lms.localhost..."
bench new-site lms.localhost \
    --force \
    --mariadb-root-password 123 \
    --admin-password Admin123! \
    --no-mariadb-socket

bench --site lms.localhost install-app payments
bench --site lms.localhost install-app lms
bench --site lms.localhost set-config developer_mode 1
bench use lms.localhost

# Restore backup jika tersedia
BACKUP_FILE="/workspace/backup/20261120_102259-lms_localhost-database.sql.gz"
if [ -f "$BACKUP_FILE" ]; then
    echo "[INIT] Restoring database backup..."
    bench --site lms.localhost --force restore "$BACKUP_FILE"
    bench --site lms.localhost migrate
    bench --site lms.localhost clear-cache
    echo "[INIT] Backup restored!"
fi

echo "[INIT] Starting bench..."
bench start
