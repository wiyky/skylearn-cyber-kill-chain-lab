# 06 — Panduan Instalasi (OVA — Tinggal Pakai)

Lab ini didistribusikan sebagai **appliance OVA** yang sudah jadi. Pengguna **tidak perlu build dari nol** — cukup impor ke VirtualBox, setel jaringan, nyalakan, dan lab langsung berjalan (Frappe LMS, WAF, MariaDB, PostgreSQL, modul rentan, dan Wazuh agent sudah terpasang di dalamnya).

> Semua IP, kredensial, dan data bersifat sintetis untuk lab terkontrol. Jangan jalankan di jaringan produksi.

---

## Prasyarat

| Komponen | Minimum |
|----------|---------|
| Hypervisor | VirtualBox 7.x |
| RAM host | ≥ 12 GB |
| Disk host | ≥ 80 GB kosong |

Tiga appliance:

| OVA | Peran | Host-Only IP | Login default |
|-----|------|--------------|---------------|
| `LMS-VM.ova` | Frappe LMS + WAF + MariaDB + Redis (Docker) | `10.10.0.10` | `vm1` |
| `DB-VM.ova` | PostgreSQL `skylearn_corp` | `10.10.0.3` | `vm2` |
| `Kali.ova` | Penyerang (Red Team) | `10.10.0.5` | `kali` |

> **OVA tidak disimpan di Git** (ukurannya beberapa GB). Ambil dari penyimpanan kelompok (Google Drive/USB). `.gitignore` sudah mengecualikan `*.ova`.

---

## A. Untuk Pengguna — Tinggal Pakai

### 1. Buat Host-Only Network
`File → Tools → Network Manager → Host-only Networks → Create`
- IPv4 `10.10.0.1` / `255.255.255.0`, **DHCP nonaktif**.

### 2. Import tiap OVA
`File → Import Appliance` → pilih `LMS-VM.ova` → Import. Ulangi untuk `DB-VM.ova` & `Kali.ova`.

### 3. Pastikan adapter jaringan
Untuk tiap VM: `Settings → Network` →
- **Adapter 2 = Host-Only** (`10.10.0.1`) — wajib, ini bidang lab.
- Adapter 1 = NAT (internet), Adapter 3 = Bridged (opsional, untuk SSH/dashboard).

### 4. Nyalakan & verifikasi
Boot ketiga VM. IP statis sudah tertanam di appliance:
```bash
ip a | grep 10.10.0          # LMS .10 · DB .3 · Kali .5
curl -I http://10.10.0.10    # dari Kali → HTTP 200 (LMS siap)
```
Kalau ketiganya saling ping di `10.10.0.0/24`, lab siap.

### 5. Jalankan skenario
```bash
# dari Kali
cd attack && bash attack_kelompok11.sh
```
Buka **Wazuh Dashboard** → Security Events → filter `rule.id:100401` (SSTI) / `rule.id:100704` (DB destruction) untuk melihat deteksi. Alur lengkap: [03-redteam.md](03-redteam.md) · deteksi: [04-blueteam-deteksi.md](04-blueteam-deteksi.md).

> Selesai. Tidak ada instalasi lain — semua service auto-start saat boot.

---

## B. Untuk Penyedia Lab — Cara Membuat OVA

Setelah VM dibangun & dikonfigurasi, ekspor jadi appliance agar bisa dibagikan:

1. Pastikan tiap service auto-start saat boot:
   ```bash
   # LMS-VM — stack Docker naik otomatis (restart: unless-stopped sudah di compose)
   docker compose ps          # semua container Up
   # DB-VM — PostgreSQL enabled
   sudo systemctl is-enabled postgresql    # enabled
   # Wazuh agent
   sudo systemctl is-enabled wazuh-agent   # enabled
   ```
2. **Shutdown** VM (bukan save state) agar OVA bersih.
3. VirtualBox: `File → Export Appliance` → pilih VM → format **OVF 1.0 / 2.0** → simpan `*.ova`.
4. (Opsional) kecilkan ukuran dulu: `sudo apt clean && sudo fstrim -av` sebelum ekspor.
5. Bagikan ketiga OVA via penyimpanan kelompok; cukup rujuk tautannya di README, **jangan** commit ke Git.

> Dengan cara ini pengguna cukup **import + nyalakan** — persis bagian A.

---

## Lampiran — Build Manual (opsional, kalau tanpa OVA)

Kalau perlu membangun ulang dari nol (mis. memperbaiki/menyusun OVA baru), berkas provisioning asli ada di repo:

| VM | Berkas | Dokumentasi |
|----|--------|-------------|
| DB-VM | [`db-vm/`](../db-vm/) — `setup-postgresql-db-vm.sh`, `generate-seed-mahasiswa.py` | [02-infra-db-vm.md](02-infra-db-vm.md) |
| LMS-VM | [`lms-vm/`](../lms-vm/) — `docker-compose.yml`, `init.sh`, `vuln/`, `wazuh/` | [01-infra-lms-vm.md](01-infra-lms-vm.md) |
| Deteksi | [`lms-vm/wazuh/wazuh_rules_serangan2.xml`](../lms-vm/wazuh/wazuh_rules_serangan2.xml) | [04-blueteam-deteksi.md](04-blueteam-deteksi.md) |

Ringkas: set IP statis (netplan) → DB-VM jalankan `setup-postgresql-db-vm.sh` → LMS-VM `docker compose up -d` (image `lms-frappe:xyz` + volume `lms_mariadb-data`) → pasang modul vuln + Wazuh agent → ekspor OVA (bagian B).
