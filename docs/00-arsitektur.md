# 00 — Arsitektur & Topologi Jaringan

Lab mensimulasikan infrastruktur e-learning **SkyLearn LMS "Universitas XYZ"** yang terintegrasi dengan database akademik, lengkap dengan monitoring Wazuh SIEM — lalu diserang end-to-end dari sebuah mesin Kali.

> **Insiden `INC-20261214-001`** (14 Desember 2026): rangkaian 21 langkah serangan berujung pada eksfiltrasi + perusakan data akademik ~5.000 mahasiswa.

---

## 🗺️ Tiga Zona

```
┌────────────────────────────────────────────────────────────────────────┐
│                         LAB CYBER KILL CHAIN                              │
│                                                                           │
│   ZONA PENYERANG            ZONA APLIKASI              ZONA DATA           │
│  ┌───────────────┐       ┌────────────────────┐    ┌──────────────────┐   │
│  │  Kali Linux   │       │      LMS-VM         │    │      DB-VM       │   │
│  │ nmap, whatweb │  HTTP │ Nginx + WAF ModSec  │psql│ PostgreSQL 14    │   │
│  │ nikto,gobuster│──────▶│   └▶ Frappe LMS     │5432│ skylearn_corp    │   │
│  │ ffuf, curl,   │ :80   │       └▶ MariaDB    │───▶│ mahasiswa 5000   │   │
│  │ psql, openssl │       │          Redis      │    │ nilai_akademik   │   │
│  │               │◀──────│                     │    │ 30000 · dosen    │   │
│  │ 10.10.0.5     │ 4444  │ 192.168.43.159 /    │    │ (pgcrypto AES)   │   │
│  │               │◀══════│ 10.10.0.10          │    │ 10.10.0.3        │   │
│  └───────────────┘ 5555  └──────────┬──────────┘    └────────┬─────────┘   │
│                   (exfil)  agent 017 │               agent 015 │           │
│                                      ▼                          ▼          │
│                          ┌──────────────────────────────────────────┐     │
│                          │   Wazuh SIEM Manager (Docker)             │     │
│                          │   index wazuh-alerts-*  → repo Blue Team  │     │
│                          └──────────────────────────────────────────┘     │
└────────────────────────────────────────────────────────────────────────┘
```

| Zona | Mesin | Peran |
|------|-------|-------|
| **Penyerang** | Kali Linux | Menjalankan seluruh 21 langkah Kill Chain |
| **Aplikasi** | LMS-VM | Frappe LMS di Docker, di belakang WAF; MariaDB simpan akun (`tabUser`/`__Auth`) |
| **Data** | DB-VM | PostgreSQL berisi data akademik terenkripsi — target eksfiltrasi & perusakan |
| **Monitoring** | Wazuh Manager | Menerima log dari agent LMS-VM (017) & DB-VM (015) |

---

## 🌐 Peta Aset & IP

| Aset | IP Lab | Catatan |
|------|--------|---------|
| Kali (attacker) | `10.10.0.5` | Sumber serangan & tujuan reverse shell/exfil |
| LMS-VM | `192.168.43.159` (web) / `10.10.0.10` (host-only) | Titik masuk; container `lms-frappe-1` |
| DB-VM | `10.10.0.3` | Database `skylearn_corp` |
| Wazuh Manager | container Docker (host terpisah) | Index `wazuh-alerts-*` |

### Port & arah komunikasi

| Dari | Ke | Port | Keterangan |
|------|-----|------|------------|
| Kali | LMS web | `80` | Recon, info disclosure, login, BAC, SSTI |
| LMS container | DB-VM | `5432` | **Satu-satunya** jalur yang diizinkan ke DB (pivot `psql`/`pg_dump`) |
| LMS container | Kali | `4444` | Reverse shell (C2) |
| LMS container | Kali | `5555` | Eksfiltrasi data terenkripsi |
| agent 017/015 | Wazuh Manager | `1514/1515` | Pengiriman log & enrolment |

> **Segmentasi yang memaksa jalur serangan:** DB-VM hanya menerima `5432` dari `10.10.0.10` (`pg_hba.conf` + UFW); Kali tak bisa menyentuh DB langsung. Attacker **wajib** kuasai LMS dulu → pivot. Semua jejak egress `4444`/`5555` menjadi anomali yang ditangkap Wazuh.

---

## 🧱 Stack di LMS-VM (Docker)

```
Kali :80
   │
   ▼
┌────────────────────┐  proxy :8000  ┌────────────────┐
│ waf (ModSecurity   │──────────────▶│ frappe          │
│ CRS, DetectionOnly)│               │ lms-frappe:xyz  │
└────────────────────┘               │ (Werkzeug/Jinja2)│
                                      └──────┬──────────┘
                           ┌─────────────────┴───────────────┐
                           ▼                                  ▼
                     ┌───────────┐                      ┌──────────┐
                     │ mariadb   │ tabUser, __Auth      │ redis    │
                     └───────────┘                      └──────────┘
```

4 container: `lms-waf-1`, `lms-frappe-1`, `lms-mariadb-1`, `lms-redis-1`.
- **MariaDB** → akun & autentikasi Frappe (`tabUser`, `__Auth`).
- **PostgreSQL (DB-VM)** → data akademik sensitif terenkripsi.

---

## 🩹 Tiga Celah Akar (sengaja ditanam)

| Celah | Lokasi | Dipakai pada langkah |
|-------|--------|----------------------|
| **CWE-200** Information Disclosure | `get_lms_settings` (allow_guest) bocorkan default password | 06 → 07 |
| **CWE-285** Broken Access Control | `update_profile_settings` terima field `roles` (mass assignment) | 08 |
| **CVE-2019-8341** / **CWE-1336** SSTI Jinja2 *(OWASP A03:2021 Injection)* | Render template mentah pada Generate PDF Laporan Akademik | 09 → 10 |

Ditambah **CWE-312** (kredensial plaintext di `site_config.json`) dan **CWE-284** (akses DB berlebih) sebagai pengungkit lateral movement.

Detail build & kerentanan: [01-infra-lms-vm.md](01-infra-lms-vm.md) · [02-infra-db-vm.md](02-infra-db-vm.md).
Narasi serangan: [03-redteam.md](03-redteam.md). Deteksi: [04-blueteam-deteksi.md](04-blueteam-deteksi.md).
