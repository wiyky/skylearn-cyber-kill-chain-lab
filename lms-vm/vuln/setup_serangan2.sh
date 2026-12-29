#!/bin/bash
# ============================================================
# Setup Serangan 2 — Tanam Vulnerability ke Frappe LMS
# Jalankan di: LMS VM (10.10.0.10) sebagai user yang bisa docker exec
# Container target: lms-frappe-1
# ============================================================

CONTAINER="lms-frappe-1"
BENCH="/home/frappe/frappe-bench"
SITE="site1.local"
APP_DIR="${BENCH}/apps/lms/lms"
FILES_DIR="${BENCH}/sites/${SITE}/public/files"

echo "════════════════════════════════════════════════"
echo " Setup Serangan 2 — Frappe LMS Vulnerability"
echo " PKL BSSN Dit.KSS PM — Kelompok 11"
echo "════════════════════════════════════════════════"
echo ""

# ── 1. Install sudo di container ──────────────────────────────
echo "[1/5] Install sudo di container..."
docker exec -u root ${CONTAINER} bash -c "
    apt-get update -qq 2>/dev/null
    apt-get install -y --no-install-recommends sudo postgresql-client 2>/dev/null
    echo '[OK] sudo + postgresql-client terinstall'
"

# ── 2. Tambah sudoers misconfig ───────────────────────────────
echo "[2/5] Tambah sudoers misconfiguration (T1548.003)..."
docker exec -u root ${CONTAINER} bash -c "
    echo 'frappe ALL=(ALL) NOPASSWD: /usr/bin/python3' > /etc/sudoers.d/frappe-vuln
    chmod 0440 /etc/sudoers.d/frappe-vuln
    echo '[OK] sudo misconfig: frappe -> NOPASSWD python3'
"

# ── 3. Tanam vulnerable API endpoint ke Frappe ───────────────
echo "[3/5] Tanam dosen_vuln.py ke Frappe LMS app..."
docker exec -u root ${CONTAINER} bash -c "
    # Pastikan direktori ada
    mkdir -p ${APP_DIR}/api 2>/dev/null || true
"

# Copy file Python ke container
docker cp "$(dirname \$0)/dosen_vuln.py" ${CONTAINER}:${APP_DIR}/dosen_vuln.py
docker exec -u root ${CONTAINER} bash -c "
    chown frappe:frappe ${APP_DIR}/dosen_vuln.py
    chmod 644 ${APP_DIR}/dosen_vuln.py
    echo '[OK] dosen_vuln.py tersalin ke ${APP_DIR}/'
"

# Verifikasi endpoint terdaftar
docker exec -u frappe ${CONTAINER} bash -c "
    python3 -c 'import lms.dosen_vuln; print(\"[OK] Module lms.dosen_vuln loaded\")' 2>&1
"

# ── 4. Taruh CSV di direktori publik Frappe ───────────────────
echo "[4/5] Taruh akun_maba_2026.csv di /files/ Frappe..."
docker exec -u root ${CONTAINER} mkdir -p ${FILES_DIR}
docker cp "$(dirname \$0)/akun_maba_2026.csv" ${CONTAINER}:${FILES_DIR}/akun_maba_2026.csv
docker exec -u root ${CONTAINER} bash -c "
    chown frappe:frappe ${FILES_DIR}/akun_maba_2026.csv
    chmod 644 ${FILES_DIR}/akun_maba_2026.csv
    echo '[OK] CSV ditempatkan di ${FILES_DIR}/akun_maba_2026.csv'
    echo '[OK] Dapat diakses di: http://10.10.0.10/files/akun_maba_2026.csv'
"

# ── 5. Restart Frappe supaya endpoint terdaftar ───────────────
echo "[5/5] Restart Frappe gunicorn..."
docker exec -u frappe ${CONTAINER} bash -c "
    cd ${BENCH}
    bench restart 2>/dev/null || supervisorctl restart all 2>/dev/null || true
    echo '[OK] Frappe restarted'
"

echo ""
echo "════════════════════════════════════════════════"
echo " Setup selesai. Verifikasi:"
echo "   curl http://10.10.0.10/files/akun_maba_2026.csv"
echo "   # → harus return isi CSV"
echo ""
echo " Endpoints baru:"
echo "   POST /api/method/lms.dosen_vuln.dosen_upload_materi"
echo "   POST /api/method/lms.dosen_vuln.run_materi_script"
echo "════════════════════════════════════════════════"

# ── 6. Tambah Wazuh rules untuk Serangan 2 ───────────────────
echo ""
echo "[BONUS] Tambah Wazuh custom rules untuk Serangan 2?"
echo "   Jalankan add_wazuh_rules_serangan2.sh di Wazuh Manager"
