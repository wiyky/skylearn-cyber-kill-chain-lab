# SkyLearn Cyber Kill Chain Lab

> Simulasi **Cyber Kill Chain** end-to-end pada Frappe LMS "Universitas XYZ" — mencakup **pembangunan infrastruktur** (LMS VM + DB VM), **Red Team** (serangan), dan **Blue Team** (deteksi Wazuh + respons insiden).
> Dikerjakan untuk PKL di **BSSN — Dit. KSS PM**, **Kelompok 11**, Politeknik Siber dan Sandi Negara.

Repo ini adalah dokumentasi **lengkap satu lab** dari tiga sisi sekaligus: bagaimana lab **dibangun**, bagaimana ia **diserang**, dan bagaimana serangan itu **terdeteksi & ditangani**.

> 📎 Tim juga punya repo pendamping yang memperdalam sisi SOC (playbook NIST penuh, tiket insiden, 67 tangkapan layar bukti): **[iifianxx/skylearn-incident-demo](https://github.com/iifianxx/skylearn-incident-demo)**. Halaman Blue Team di repo ini merangkum intinya dan menautkannya.

---

## 📖 Dokumentasi (HTML interaktif)

Panduan lengkap tersedia sebagai situs HTML bertema *Notebook* (sidebar, pencarian, daftar isi, tombol Copy, mode gelap/terang). Buka lewat salah satu cara:

- **GitHub Pages** (jika sudah diaktifkan): **https://wiyky.github.io/skylearn-cyber-kill-chain-lab/**
- **Langsung render tanpa setup** (via htmlpreview): klik kolom **HTML** di bawah.

| # | Halaman | HTML (render langsung) | Markdown |
|---|---------|------------------------|----------|
| — | **Beranda** | [buka](https://htmlpreview.github.io/?https://github.com/wiyky/skylearn-cyber-kill-chain-lab/blob/main/docs/index.html) | [index.md](docs/index.md) |
| 00 | Arsitektur & Topologi | [buka](https://htmlpreview.github.io/?https://github.com/wiyky/skylearn-cyber-kill-chain-lab/blob/main/docs/00-arsitektur.html) | [00-arsitektur.md](docs/00-arsitektur.md) |
| 01 | Infrastruktur — LMS VM | [buka](https://htmlpreview.github.io/?https://github.com/wiyky/skylearn-cyber-kill-chain-lab/blob/main/docs/01-infra-lms-vm.html) | [01-infra-lms-vm.md](docs/01-infra-lms-vm.md) |
| 02 | Infrastruktur — DB VM | [buka](https://htmlpreview.github.io/?https://github.com/wiyky/skylearn-cyber-kill-chain-lab/blob/main/docs/02-infra-db-vm.html) | [02-infra-db-vm.md](docs/02-infra-db-vm.md) |
| 03 | Red Team (21 Langkah) | [buka](https://htmlpreview.github.io/?https://github.com/wiyky/skylearn-cyber-kill-chain-lab/blob/main/docs/03-redteam.html) | [03-redteam.md](docs/03-redteam.md) |
| 04 | Blue Team — Deteksi | [buka](https://htmlpreview.github.io/?https://github.com/wiyky/skylearn-cyber-kill-chain-lab/blob/main/docs/04-blueteam-deteksi.html) | [04-blueteam-deteksi.md](docs/04-blueteam-deteksi.md) |
| 05 | Blue Team — Respons | [buka](https://htmlpreview.github.io/?https://github.com/wiyky/skylearn-cyber-kill-chain-lab/blob/main/docs/05-blueteam-respons.html) | [05-blueteam-respons.md](docs/05-blueteam-respons.md) |
| 06 | Instalasi (OVA) | [buka](https://htmlpreview.github.io/?https://github.com/wiyky/skylearn-cyber-kill-chain-lab/blob/main/docs/06-instalasi.html) | [06-instalasi.md](docs/06-instalasi.md) |

> 💡 **htmlpreview** merender HTML dari repo tanpa perlu mengaktifkan Pages. Untuk pengalaman tercepat & URL rapi, aktifkan **GitHub Pages** (Settings → Pages → Branch `main` / folder `/docs`).

---

## 🎯 Ringkasan

| | |
|---|---|
| **Target** | Frappe LMS (Universitas XYZ) — Python / Werkzeug / Jinja2 |
| **Framework serangan** | Lockheed Martin Cyber Kill Chain (7 fase) |
| **Attacker** | Kali Linux — `10.10.0.5` |
| **LMS VM** | Docker (WAF → Frappe → MariaDB → Redis) — web `192.168.43.159` / `10.10.0.10` |
| **DB VM** | PostgreSQL 14 + pgcrypto (data akademik terenkripsi) — `10.10.0.3` |
| **Monitoring** | Wazuh SIEM (agent di LMS VM & DB VM) → lihat repo Blue Team |

---

## 📍 Rantai Serangan (21 Langkah, 7 Fase)

Satu rantai penuh yang disinkronkan dengan 21 rule deteksi Wazuh, merangkai **tiga celah akar**:

| Celah | Teknik | Langkah |
|-------|--------|---------|
| **CWE-200** Information Disclosure | `get_lms_settings` bocorkan default password | 06–07 |
| **CWE-285** Broken Access Control | `update_profile_settings` mass assignment (role → Instructor) | 08 |
| **CVE-2019-8341** / **CWE-1336** SSTI Jinja2 *(OWASP A03:2021)* | RCE lewat Generate PDF / preview → reverse shell | 09–10 |

Lalu: credential harvest → crontab persistence → lateral movement (MariaDB `tabUser`/`__Auth` + PostgreSQL `skylearn_corp`) → staging → ransomware OpenSSL → eksfiltrasi (port 5555) → **DB destruction** (`TRUNCATE`/`DELETE`) → ransom note → anti-forensics.

Narasi lengkap tiap langkah: **[docs/03-redteam.md](docs/03-redteam.md)**. Sisi deteksinya (21 rule): **[docs/04-blueteam-deteksi.md](docs/04-blueteam-deteksi.md)**.

---

## 🗂️ Struktur Repo

```
skylearn-lab/
├── README.md
├── docs/                      # Dokumentasi bergaya Notebook (buka index.md)
│   ├── index.md
│   ├── 00-arsitektur.md         # Topologi & arsitektur jaringan lab
│   ├── 01-infra-lms-vm.md       # Build LMS VM (Docker: WAF/Frappe/MariaDB/Redis)
│   ├── 02-infra-db-vm.md        # Build DB VM (PostgreSQL + pgcrypto + seed)
│   ├── 03-redteam.md            # Red Team — 7 fase Kill Chain
│   ├── 04-blueteam-deteksi.md   # Blue Team — deteksi Wazuh (pipeline + rules)
│   ├── 05-blueteam-respons.md   # Blue Team — respons insiden, forensik, recovery
│   ├── 06-instalasi.md          # Panduan instalasi OVA (tinggal pakai) + ekspor OVA
│   └── assets/                  # Tema Notebook (style.css, app.js)
├── lms-vm/                    # Berkas provisioning LMS VM
│   ├── docker-compose.yml
│   ├── init.sh
│   ├── coraza/                # Override WAF (ModSecurity CRS)
│   ├── vuln/                  # Modul rentan yang sengaja dipasang (SSTI)
│   └── wazuh/                 # Custom rules untuk agent LMS
├── db-vm/                     # Berkas provisioning DB VM
│   ├── setup-postgresql-db-vm.sh
│   ├── generate-seed-mahasiswa.py
│   ├── plant-db-creds-on-lms.sh
│   └── README.md
└── attack/                    # Script Red Team (dijalankan dari Kali)
    ├── attack_kelompok11.sh
    ├── attack_kelompok11_v2.sh
    ├── serangan2_kali.sh
    └── attack-simulation.sh
```

---

## 🚀 Cara Pakai (ringkas)

> ⚠️ **Lingkungan lab terkontrol saja.** Semua IP, kredensial, dan data di repo ini bersifat sintetis untuk keperluan edukasi PKL. Jangan dijalankan di sistem yang bukan milik/izin Anda.

Lab didistribusikan sebagai **OVA — tinggal pakai** (tidak perlu build dari nol):

1. **Import OVA** (`LMS-VM`, `DB-VM`, `Kali`) ke VirtualBox & setel Host-Only `10.10.0.0/24` → **[docs/06-instalasi.md](docs/06-instalasi.md)**.
2. **Nyalakan** ketiga VM; semua service auto-start (`curl -I http://10.10.0.10` → 200).
3. **Jalankan serangan** dari Kali:
   ```bash
   cd attack
   bash attack_kelompok11.sh
   ```
4. **Amati deteksi** di dashboard Wazuh & tangani insiden: [docs/04](docs/04-blueteam-deteksi.md) + [docs/05](docs/05-blueteam-respons.md).

> Build dari nol / cara ekspor OVA: lihat [docs/06-instalasi.md](docs/06-instalasi.md) bagian B & Lampiran.

---

## 👥 Kelompok 11

- **Delon Nelson** — Ketua
- Alfian Reo
- Hotmaria Margaretha
- Keisha Naila
- Anita Nafisa

**Politeknik Siber dan Sandi Negara** · PKL BSSN — Dit. KSS PM · 2026

---

## ⚖️ Disclaimer

Repo ini dibuat **murni untuk tujuan edukasi dan latihan pertahanan siber** dalam lingkungan lab terisolasi. Kerentanan (SSTI, kredensial plaintext, superuser DB) **sengaja** dipasang sebagai bahan latihan deteksi & respons. Jangan gunakan teknik di sini terhadap sistem tanpa izin tertulis.
