# 01 — Infrastruktur: LMS VM

LMS VM menjalankan **Frappe LMS** di dalam Docker, di belakang **WAF ModSecurity**. VM ini adalah titik masuk pertama attacker (lewat HTTP :80) sekaligus pijakan untuk pivot ke DB VM.

- **OS:** Ubuntu Server 22.04 LTS
- **IP operasional:** `10.10.0.10` (Host-Only, `enp0s8`)
- **IP manajemen:** `192.168.100.140` (Bridged)
- **Engine:** Docker + Docker Compose

Berkas provisioning ada di [`lms-vm/`](../lms-vm/).

---

## 1. Stack Docker

Stack didefinisikan di [`lms-vm/docker-compose.yml`](../lms-vm/docker-compose.yml) dengan 4 service:

| Service | Image | Port (host) | Peran |
|---------|-------|-------------|-------|
| `waf` | `owasp/modsecurity-crs:nginx-alpine` | `80 → 8080` | Reverse proxy + ModSecurity CRS |
| `frappe` | `lms-frappe:xyz` | `8001 → 8000`, `9000` | Aplikasi Frappe LMS |
| `mariadb` | `mariadb:10.8` | internal | DB operasional Frappe |
| `redis` | `redis:alpine` | internal | Cache / queue / socketio |

Poin penting dari compose:

```yaml
waf:
  image: owasp/modsecurity-crs:nginx-alpine
  environment:
    - MODSEC_RULE_ENGINE=DetectionOnly   # WAF mode deteksi (tidak memblokir)
    - BACKEND=http://frappe:8000
    - PARANOIA=1
    - ANOMALY_INBOUND=5
    - ANOMALY_OUTBOUND=4
  ports:
    - "80:8080"
```

> **Desain lab:** WAF sengaja dijalankan dalam mode **`DetectionOnly`**. Serangan tidak diblokir, tapi tiap payload dicatat ke audit log ModSecurity — sumber telemetri penting bagi Wazuh (lihat repo Blue Team). Ini membuat jejak serangan terlihat jelas tanpa menghentikan demonstrasi Kill Chain.

MariaDB memakai volume eksternal `lms_mariadb-data` agar data site Frappe persisten lintas rebuild:

```yaml
volumes:
  mariadb-data:
    external: true
    name: lms_mariadb-data
```

---

## 2. Inisialisasi Frappe

Container `frappe` menjalankan [`lms-vm/init.sh`](../lms-vm/init.sh) saat start. Script ini:

1. Deteksi apakah bench sudah ada → kalau ya langsung `bench start`.
2. Kalau belum: `bench init`, arahkan ke host `mariadb` & `redis`, pasang app `payments` dan `lms`.
3. Buat site `lms.localhost` (admin password di-set di sini), aktifkan `developer_mode`.
4. Restore backup database bila tersedia.

```bash
bench new-site lms.localhost \
    --force \
    --mariadb-root-password 123 \
    --admin-password Admin123! \
    --no-mariadb-socket
bench --site lms.localhost install-app lms
bench --site lms.localhost set-config developer_mode 1
```

> **Catatan menjalankan PHP/CLI di container:** perintah bench/CLI dijalankan sebagai user aplikasi, mis. `docker exec -u frappe lms-frappe-1 bench ...`, untuk menghindari file milik root yang merusak izin `sites/`.

---

## 3. Tiga Celah yang Sengaja Ditanam

LMS-VM sengaja memuat **tiga celah akar** yang dirangkai pada rantai 21 langkah (lihat [Red Team](03-redteam.md)). Modul & endpoint rentan ada di [`lms-vm/vuln/`](../lms-vm/vuln/) — [`dosen_vuln.py`](../lms-vm/vuln/dosen_vuln.py) dan [`setup_serangan2.sh`](../lms-vm/vuln/setup_serangan2.sh).

| Celah | Endpoint | Perilaku |
|-------|----------|----------|
| **CWE-200** Information Disclosure | `GET /api/method/lms.lms.api.get_lms_settings` (allow_guest) | Bocorkan format akun mahasiswa + default password. Modul lab juga mengekspos `get_mahasiswa_list` (CSV 5.000 maba). |
| **CWE-285** Broken Access Control | `POST /api/method/lms.lms.api.update_profile_settings` | Mass assignment: terima field `roles` → mahasiswa naik jadi Instructor. Modul lab juga punya `dosen_upload_materi` (upload tanpa cek role) + `run_materi_script` (RCE). |
| **CVE-2019-8341** / **CWE-1336** SSTI Jinja2 *(OWASP A03:2021)* | Generate PDF Laporan Akademik / `course_search_preview` | Render template mentah tanpa `SandboxedEnvironment` → `{{7*7}}` = `49`, `subprocess.Popen` → RCE. |

```
# PoC SSTI
POST /api/method/lms.api.course_search_preview
     query={{7*7}}        → 49   (Jinja2 unsandboxed)
```

> Memetakan ke **OWASP A01 (BAC)**, **A03 (Injection)**, **A05 (Misconfig)**. Sengaja dibiarkan rentan sebagai bahan latihan deteksi & respons. Perbaikannya dibahas di [05-blueteam-respons.md](05-blueteam-respons.md#tahap-5--containment-eradication--hardening).

---

## 4. Kredensial yang "Ditanam" untuk Dipanen

Agar skenario credential-harvesting realistis, konfigurasi kredensial DB VM diletakkan di berkas yang bisa dibaca setelah RCE:

- `site_config.json` Frappe berisi `db_password` dan `enc_key`.
- Script [`db-vm/plant-db-creds-on-lms.sh`](../db-vm/plant-db-creds-on-lms.sh) menanam berkas konfigurasi berisi kredensial ke DB VM.

Setelah attacker mendapat RCE sebagai user `frappe`, ia membaca berkas ini untuk memperoleh:

| Item | Contoh nilai (lab) | Dipakai untuk |
|------|--------------------|---------------|
| `db_host` | `10.10.0.3` | Alamat DB VM |
| `db_password` | *(nilai lab)* | Login PostgreSQL |
| `enc_key` | *(nilai lab)* | Dekripsi kolom pgcrypto di DB VM |

> **OWASP A02 / A05:2021** — kredensial & kunci enkripsi tersimpan plaintext di berkas konfigurasi. Inilah "jembatan" dari RCE di LMS menuju dekripsi data di DB VM.

---

## 5. Telemetri untuk Wazuh (agent 017)

LMS VM memasang **Wazuh agent (017)** dengan 8 jalur telemetri (Parent Rule):

| Sumber | Parent Rule | Dipakai mendeteksi |
|--------|-------------|---------------------|
| Nginx access | 31100/31101/31104/31108, 31151 | Recon, info disclosure, login, akses endpoint |
| WAF ModSecurity (`waf-audit.log`) | 100011 | Payload SSTI/BAC di body JSON POST |
| Auditd | 100012/100013, 80700 | Eksekusi command via RCE (teks & HEX) |
| Bash Trap | 100014/100015 | Perintah dalam reverse shell |
| Firewall egress | 4100 | Koneksi keluar `:4444` (C2) & `:5555` (exfil) |
| Suricata IDS | 86601 | Signature reverse shell & transfer besar |
| Wazuh FIM | 550/554 | Perubahan crontab, staging `/tmp`, ransom note |
| MariaDB Audit | 100017 | Dump `tabUser`/`__Auth`, `DELETE` destruktif |

Custom rule disertakan di [`lms-vm/wazuh/wazuh_rules_serangan2.xml`](../lms-vm/wazuh/wazuh_rules_serangan2.xml). Daftar 21 rule (Parent→Child) & pipeline lengkap: **[04-blueteam-deteksi.md](04-blueteam-deteksi.md)**.

---

## 6. Firewall (UFW) LMS VM

Ringkas aturan UFW yang relevan:

| Aturan | Tujuan |
|--------|--------|
| `allow 22` dari `10.10.0.0/24` | SSH manajemen dari jaringan lab |
| `allow 80` | Akses HTTP ke WAF/Frappe |
| `allow out 5432` ke `10.10.0.3` | Koneksi aplikasi ke DB VM |

> Egress `:4444` (reverse shell) dan `:5555` (eksfiltrasi) **tidak** dibuka eksplisit — koneksi keluar ini justru menjadi anomali yang dicatat UFW (Parent Rule 4100) & Suricata, lalu diteruskan ke Wazuh. Saat containment, kedua port ini diblokir eksplisit (lihat [05](05-blueteam-respons.md)).
