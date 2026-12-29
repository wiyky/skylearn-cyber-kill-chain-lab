#!/bin/bash
# DB VM — Ganti MariaDB ke PostgreSQL
# Jalankan sebagai: sudo bash setup-postgresql-db-vm.sh
set -e

DB_NAME="skylearn_corp"
DB_USER="skylearn_app"
DB_PASS="SkyL3arn@ppP4ss"
LMS_IP="10.10.0.10"

echo "=== [1/5] Hapus MariaDB (jika ada) ==="
systemctl stop mariadb 2>/dev/null || true
apt remove --purge -y mariadb-server mariadb-client mariadb-common mysql-common 2>/dev/null || true
apt autoremove -y 2>/dev/null || true
rm -rf /var/lib/mysql /etc/mysql

echo "=== [2/5] Install PostgreSQL ==="
apt-get update -qq
apt-get install -y postgresql postgresql-contrib

systemctl enable postgresql
systemctl start postgresql

echo "=== [3/5] Konfigurasi PostgreSQL — izinkan koneksi dari LMS VM ==="
PG_VERSION=$(psql --version | awk '{print $3}' | cut -d. -f1)
PG_CONF="/etc/postgresql/${PG_VERSION}/main/postgresql.conf"
PG_HBA="/etc/postgresql/${PG_VERSION}/main/pg_hba.conf"

# Listen ke semua interface
sed -i "s/#listen_addresses = 'localhost'/listen_addresses = '*'/" "$PG_CONF"

# Aktifkan logging untuk Wazuh
cat >> "$PG_CONF" <<EOF

# Lab logging (untuk Wazuh SIEM)
log_connections = on
log_disconnections = on
log_statement = 'all'
log_min_duration_statement = 0
EOF

# Izinkan koneksi dari LMS VM
echo "host    ${DB_NAME}    ${DB_USER}    ${LMS_IP}/32    md5" >> "$PG_HBA"

systemctl restart postgresql

echo "=== [4/5] Buat database, user, dan data ==="
sudo -u postgres psql <<EOF
-- Buat user aplikasi (superuser agar COPY FROM PROGRAM bisa dipakai)
CREATE USER ${DB_USER} WITH PASSWORD '${DB_PASS}' SUPERUSER;

-- Buat database
CREATE DATABASE ${DB_NAME} OWNER ${DB_USER};
EOF

sudo -u postgres psql -d "${DB_NAME}" <<'SQLEOF'
-- Tabel data mahasiswa (target exfiltration)
CREATE TABLE IF NOT EXISTS seed_lab_data (
    id SERIAL PRIMARY KEY,
    nim VARCHAR(20) NOT NULL,
    nama VARCHAR(100) NOT NULL,
    program_studi VARCHAR(100),
    fakultas VARCHAR(100),
    angkatan INTEGER,
    email VARCHAR(100),
    no_telp VARCHAR(20),
    ipk DECIMAL(3,2),
    status_aktif BOOLEAN DEFAULT true,
    alamat TEXT,
    tanggal_lahir DATE,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Tabel pegawai
CREATE TABLE IF NOT EXISTS pegawai (
    id SERIAL PRIMARY KEY,
    nip VARCHAR(20) NOT NULL,
    nama VARCHAR(100) NOT NULL,
    jabatan VARCHAR(100),
    unit_kerja VARCHAR(100),
    email VARCHAR(100),
    gaji DECIMAL(12,2),
    username VARCHAR(50),
    password_hash VARCHAR(255),
    created_at TIMESTAMP DEFAULT NOW()
);

-- Tabel dokumen rahasia
CREATE TABLE IF NOT EXISTS dokumen_rahasia (
    id SERIAL PRIMARY KEY,
    kode_dok VARCHAR(20),
    judul VARCHAR(200),
    klasifikasi VARCHAR(20),
    isi_ringkas TEXT,
    pemilik VARCHAR(100),
    tgl_buat DATE,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Tabel credential sistem (target utama harvest)
CREATE TABLE IF NOT EXISTS sistem_credential (
    id SERIAL PRIMARY KEY,
    nama_sistem VARCHAR(100),
    url VARCHAR(200),
    username VARCHAR(100),
    password_plain VARCHAR(100),
    keterangan TEXT,
    created_at TIMESTAMP DEFAULT NOW()
);

-- Insert data pegawai
INSERT INTO pegawai (nip, nama, jabatan, unit_kerja, email, gaji, username, password_hash) VALUES
('198501012010011001', 'Budi Santoso', 'Kepala Seksi', 'Dit. KSS PM', 'budi.santoso@bssn.go.id', 12500000, 'budi.santoso', '$2y$10$hash1'),
('199203052015012002', 'Sari Dewi', 'Analis Kebijakan', 'Dit. KSS PM', 'sari.dewi@bssn.go.id', 9800000, 'sari.dewi', '$2y$10$hash2'),
('198807182012011003', 'Ahmad Fauzi', 'Pranata Komputer', 'Dit. KSS PM', 'ahmad.fauzi@bssn.go.id', 8500000, 'ahmad.fauzi', '$2y$10$hash3');

-- Insert dokumen rahasia
INSERT INTO dokumen_rahasia (kode_dok, judul, klasifikasi, isi_ringkas, pemilik, tgl_buat) VALUES
('DOK-2026-001', 'Rencana Strategis Keamanan Siber 2026-2030', 'RAHASIA', 'Dokumen perencanaan strategis keamanan siber nasional.', 'Budi Santoso', '2026-01-15'),
('DOK-2026-002', 'Laporan Insiden Siber Q1 2026', 'TERBATAS', 'Rekapitulasi insiden siber Q1 2026.', 'Sari Dewi', '2026-04-01'),
('DOK-2026-003', 'Daftar IP Infrastruktur Kritis', 'RAHASIA', 'Inventaris IP infrastruktur kritis yang dimonitor BSSN.', 'Budi Santoso', '2026-03-10');

-- Insert credential sistem
INSERT INTO sistem_credential (nama_sistem, url, username, password_plain, keterangan) VALUES
('SIEM Internal', 'http://192.168.100.50:9200', 'elastic', 'Elastic@BSSN2026!', 'Elasticsearch SIEM cluster'),
('Backup Server', 'ftp://10.10.0.20', 'backup_admin', 'Backp@dm1n#2026', 'Server backup data pegawai'),
('Mail Server', 'https://mail.bssn.go.id', 'postmaster', 'M4il@BSSN2026!', 'Mail server administrasi');

SQLEOF

echo "=== [4b/5] Seed 5000 data mahasiswa ==="
sudo -u postgres psql -d "${DB_NAME}" -f /tmp/seed_mahasiswa.sql

echo "=== [5/5] Update UFW — ganti port 3306 ke 5432 ==="
ufw delete allow from ${LMS_IP} to any port 3306 proto tcp 2>/dev/null || true
ufw allow from ${LMS_IP} to any port 5432 proto tcp comment 'PostgreSQL dari LMS VM'
ufw status verbose

echo ""
echo "============================================"
echo " DB VM PostgreSQL setup selesai!"
echo " DB Name : ${DB_NAME}"
echo " DB User : ${DB_USER} (SUPERUSER)"
echo " DB Pass : ${DB_PASS}"
echo " Port    : 5432"
echo " Akses dari : ${LMS_IP}"
echo "============================================"
