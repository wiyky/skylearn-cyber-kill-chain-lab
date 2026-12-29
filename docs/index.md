# SkyLearn Red Team & Infrastructure Lab — Dokumentasi

Dokumentasi teknis lab **Cyber Kill Chain** pada Frappe LMS "Universitas XYZ".
PKL BSSN — Dit. KSS PM · **Kelompok 11** · Politeknik Siber dan Sandi Negara.

Repo ini mencakup **pembangunan infrastruktur**, **Red Team**, dan **Blue Team** dalam satu tempat. Repo tim **[skylearn-incident-demo](https://github.com/iifianxx/skylearn-incident-demo)** memperdalam sisi SOC (playbook penuh, tiket, 67 screenshot).

---

## 📚 Daftar Halaman

| # | Halaman | Isi |
|---|---------|-----|
| 00 | **[Arsitektur & Topologi](00-arsitektur.md)** | Zona jaringan, IP plane (Host-Only + Bridged), alur komunikasi, diagram |
| 01 | **[Infrastruktur — LMS VM](01-infra-lms-vm.md)** | Build stack Docker: WAF (ModSecurity) → Frappe → MariaDB → Redis, modul rentan, agent Wazuh |
| 02 | **[Infrastruktur — DB VM](02-infra-db-vm.md)** | PostgreSQL 14, pgcrypto AES-256, seed 5.000 mahasiswa, pg_hba & UFW |
| 03 | **[Red Team](03-redteam.md)** | 7 fase Kill Chain lengkap dengan payload & command asli |
| 04 | **[Blue Team — Deteksi](04-blueteam-deteksi.md)** | Pipeline log Wazuh, custom rules, peta deteksi per fase |
| 05 | **[Blue Team — Respons](05-blueteam-respons.md)** | NIST SP 800-61, containment, forensik, recovery, hardening |
| 06 | **[Instalasi (OVA)](06-instalasi.md)** | Import OVA & tinggal pakai; cara ekspor OVA; lampiran build manual |

---

## 🧭 Alur Baca yang Disarankan

1. Mulai dari **[Arsitektur](00-arsitektur.md)** untuk memahami peta jaringan & peran tiap mesin.
2. Lanjut ke **[LMS VM](01-infra-lms-vm.md)** dan **[DB VM](02-infra-db-vm.md)** untuk melihat bagaimana target dibangun — termasuk kerentanan yang sengaja ditanam.
3. Baca **[Red Team](03-redteam.md)** untuk mengikuti serangan dari recon sampai actions on objectives.
4. Baca **[Blue Team — Deteksi](04-blueteam-deteksi.md)** & **[Respons](05-blueteam-respons.md)** untuk melihat bagaimana setiap langkah tertangkap Wazuh dan ditangani SOC.

---

## 🔑 Legenda IP

Lab memakai dua bidang jaringan (lihat [Arsitektur](00-arsitektur.md) untuk detail):

| Mesin | Host-Only (operasional lab) | Bridged (manajemen) |
|-------|-----------------------------|---------------------|
| Kali (attacker) | `10.10.0.5` | `192.168.100.141` |
| LMS VM | `10.10.0.10` | `192.168.100.140` |
| DB VM | `10.10.0.3` | `192.168.100.139` |

> Semua serangan dijalankan di bidang **Host-Only `10.10.0.0/24`**. Bidang Bridged hanya untuk SSH manajemen & akses dashboard Wazuh.
