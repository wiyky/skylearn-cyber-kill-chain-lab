# 05 — Blue Team: Respons Insiden, Forensik & Recovery

Penanganan insiden **`INC-20261214-001`** mengikuti **NIST SP 800-61 Rev. 3** (6 tahap). Halaman ini selaras dengan playbook SOC penuh tim di **[skylearn-incident-demo](https://github.com/iifianxx/skylearn-incident-demo)** (lengkap dengan tiket, Chain of Custody, dan 67 screenshot bukti).

---

## Roadmap 6 Tahap

| Tahap | Fungsi NIST | Inti aksi |
|-------|-------------|-----------|
| 1 | Govern · Identify · Protect | Triage tiket + peta telemetri (9 jalur log) |
| 2 | Detect | Investigasi Wazuh 7 fase / 21 rules (`100100–100706`) |
| 3 | Respond (RS.MA) | Akuisisi forensik 2-VM (RAM + disk) + CoC |
| 4 | Respond (RS.AN) | Analisis Autopsy, IoC, dampak CIA Triad |
| 5 | Respond · Protect | Containment, eradication, hardening 3 celah |
| 6 | Recover | Restore DB, retest, notifikasi UU PDP |

---

## Tahap 1 — Triage Tiket & Peta Aset

Gejala tiket: mahasiswa gagal login + data akademik kosong (~14:05 WIB). Pisahkan peran:
- **MariaDB** (`tabUser`, `__Auth`) → akun & autentikasi Frappe.
- **PostgreSQL** (`skylearn_corp`: `mahasiswa`, `nilai_akademik`, `dosen`) → data akademik.

Kenali 9 jalur log aktif Wazuh (lihat [peta telemetri](04-blueteam-deteksi.md#1-peta-aset--telemetri)).

---

## Tahap 2 — Investigasi Wazuh SIEM

Rekonstruksi 21 langkah serangan via filter DQL bertahap (`100100–100706`), dari Nmap sampai `TRUNCATE`/`DELETE` dan anti-forensics. Detail tiap rule: **[04-blueteam-deteksi.md](04-blueteam-deteksi.md)**.

---

## Tahap 3 — Akuisisi & Preservasi Bukti 2 VM

```powershell
.\scripts\akuisisi_forensik_2vm_autopsy.ps1 `
  -CaseName "INC-20261214-001" `
  -Examiner "Tim SOC Kelompok 11" `
  -LmsHost "192.168.43.159" -LmsUser "vm1" `
  -DbHost "10.10.0.3" -DbUser "vm1" `
  -OutputRoot "D:\forensik"
```

- **Order of Volatility:** akuisisi RAM lebih dulu (`.lime.gz` via `avml` di `/dev/shm`), lalu citra filesystem `ext4` (`.img`) untuk LMS-VM & DB-VM.
- **Non-Alteration & CoC:** arsip asli dikunci read-only di `Master\` + `SHA256SUMS.txt` + `FORM_COC.md`; analisis hanya pada `WorkingCopy\` setelah verifikasi hash ganda `COCOK`.

> Script akuisisi & recovery (`akuisisi_forensik_2vm_autopsy.ps1`, `respond_recover_skylearn.sh`) ada di repo tim Blue Team.

---

## Tahap 4 — Analisis Autopsy, IoC & CIA Triad

**Akar gangguan 14:05 WIB** — rule `100704` + `server_audit.log` (MariaDB) + `pglog` (PostgreSQL) membuktikan:
```sql
DELETE FROM tabUser WHERE name != 'Administrator';   -- semua mahasiswa ditolak login
TRUNCATE mahasiswa, nilai_akademik, dosen CASCADE;    -- data akademik kosong
```

**Dampak CIA Triad:**
| Aspek | Dampak |
|-------|--------|
| Confidentiality | Kritis — eksfiltrasi dump ~5.000 mahasiswa & ~30.000 nilai ke `10.10.0.5:5555` |
| Integrity | Kritis — eskalasi role (BAC), manipulasi cron, penghapusan tabel & log |
| Availability | Lumpuh — seluruh akun mahasiswa tidak bisa login |

---

## Tahap 5 — Containment, Eradication & Hardening

```bash
sudo bash scripts/respond_recover_skylearn.sh
```

1. **Containment** — blokir IP penyerang `10.10.0.5` + port keluar `4444/tcp` & `5555/tcp` di UFW.
2. **Eradication** — bersihkan baris crontab backdoor, hentikan proses `/dev/tcp/` menggantung, hapus `/tmp/RANSOM_NOTE.txt` & `/tmp/loot_*`.
3. **Hardening 3 celah akar:**
   - **CWE-200** (`get_lms_settings`) → set `allow_guest=False`, hapus eksposur `default_password`.
   - **CWE-285** (`update_profile_settings`) → whitelist atribut profil, tolak parameter `roles`.
   - **CVE-2019-8341** (SSTI PDF) → ganti rendering mentah dengan `SandboxedEnvironment()` + sanitasi input.
4. **Rotasi kredensial & least privilege** — rotasi sandi MariaDB & PostgreSQL `skylearn_app` (cabut hak `TRUNCATE`), rotasi `enc_key`, `chmod 640 site_config.json`, `developer_mode=0`.

---

## Tahap 6 — Recovery, Retest & UU PDP

1. **Restore DB** — pulihkan `tabUser` (MariaDB) & `skylearn_corp` (PostgreSQL) dari backup bersih pra-insiden, wajibkan reset sandi default mahasiswa, restart `lms-frappe-1`.
2. **Verifikasi before vs after:**
   - Login mahasiswa normal kembali.
   - `get_lms_settings` anonim → `403`.
   - Injeksi `roles` → `PermissionError`.
   - `{{7*7}}` **tidak** dievaluasi jadi `49`.
   - Pantauan Wazuh 15 menit → **0 alert kritis baru**.
3. **Notifikasi UU PDP** — sesuai **Pasal 46 UU No. 27 Tahun 2022**, kebocoran data pribadi ~5.000 mahasiswa wajib diberitahukan tertulis **≤ 3×24 jam** kepada subjek data & lembaga pelindungan data pribadi.

---

## 🔗 Peta Repo Tim

| Sisi | Isi | Lokasi |
|------|-----|--------|
| Infrastruktur | Build LMS-VM & DB-VM | repo ini — [01](01-infra-lms-vm.md), [02](02-infra-db-vm.md) |
| Red Team | 21 langkah Kill Chain | repo ini — [03](03-redteam.md) |
| Blue Team — Deteksi | 21 rule Wazuh | repo ini — [04](04-blueteam-deteksi.md) |
| Blue Team — Respons | Ringkas di sini | repo ini (+ playbook penuh di [skylearn-incident-demo](https://github.com/iifianxx/skylearn-incident-demo)) |
