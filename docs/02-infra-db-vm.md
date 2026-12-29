# 02 — Infrastruktur: DB VM

DB VM menyimpan **data akademik terenkripsi** — target akhir eksfiltrasi. VM ini sengaja **tidak dapat dijangkau langsung oleh Kali**; attacker harus menguasai LMS VM dulu lalu pivot lewat `psql`.

- **OS:** Ubuntu Server 22.04 LTS
- **IP operasional:** `10.10.0.3` (Host-Only, `enp0s8`)
- **IP manajemen:** `192.168.100.139` (Bridged)
- **Engine:** PostgreSQL 14 + ekstensi `pgcrypto`

Berkas provisioning ada di [`db-vm/`](../db-vm/).

---

## 1. Instalasi PostgreSQL

Provisioning dilakukan oleh [`db-vm/setup-postgresql-db-vm.sh`](../db-vm/setup-postgresql-db-vm.sh). Garis besar:

1. Pasang `postgresql` + `postgresql-contrib`, enable service.
2. `listen_addresses = '*'` agar bisa menerima koneksi dari LMS VM.
3. Aktifkan logging penuh untuk Wazuh.
4. Buat database + user aplikasi, lalu seed data.
5. Kunci akses jaringan lewat `pg_hba.conf` + UFW.

Pengaturan logging yang dipasang (penting untuk deteksi Blue Team):

```conf
# Lab logging (untuk Wazuh SIEM)
log_connections = on
log_disconnections = on
log_statement = 'all'
log_min_duration_statement = 0
```

> Dengan `log_statement = 'all'`, setiap query — termasuk `pgp_sym_decrypt(...)` yang dipakai attacker untuk dekripsi — tercatat di log PostgreSQL dan diteruskan ke Wazuh (agent 015).

---

## 2. Skema Data Akademik (terenkripsi)

Data akademik sensitif disimpan dengan **pgcrypto (`pgp_sym_encrypt`, AES-256)**. Kolom nilai & data pribadi disimpan sebagai `bytea` terenkripsi, bukan plaintext.

Tabel inti yang ter-deploy di lab (database `skylearn_corp`):

| Tabel | Jumlah baris | Kolom kunci |
|-------|--------------|-------------|
| `mahasiswa` | ±5.000 | `id, nim, nama_lengkap, program_studi, angkatan, email, status, created_at, ipk_enc, tgl_lahir_enc` |
| `dosen` | ±100 | identitas dosen + gaji (terenkripsi) |
| `nilai_akademik` | ±30.000 | nilai per mata kuliah (terenkripsi) |

Kolom sensitif (`ipk_enc`, `tgl_lahir_enc`, nilai, gaji) disimpan `bytea` via pgcrypto. Contoh baca attacker (butuh `enc_key` dari `site_config.json` LMS):

```sql
\pset pager off   -- wajib di reverse shell dumb-terminal
SELECT nim, nama_lengkap, program_studi, email FROM mahasiswa LIMIT 5;
SELECT nim, pgp_sym_decrypt(ipk_enc, '<enc_key>') FROM mahasiswa LIMIT 5;
```

Contoh baris (data sintetis):
```
   nim    | nama_lengkap |  program_studi  |                   email
----------+--------------+-----------------+-------------------------------------------
 24041062 | Adi Agustina | Manajemen       | adi.agustina241062@student.univ-xyz.ac.id
```

> **Desain serangan:** data tidak bisa dibaca hanya dengan akses DB. Attacker **wajib** mencuri `enc_key` dari LMS dulu. Ini menautkan tabel kerentanan LMS (kredensial plaintext) dengan dampak di DB (dekripsi data).

---

## 3. Seed 5.000 Mahasiswa

Data mahasiswa sintetis dibuat oleh [`db-vm/generate-seed-mahasiswa.py`](../db-vm/generate-seed-mahasiswa.py), yang menghasilkan `seed_mahasiswa.sql` berisi 5.000 baris acak (nama, NIM per angkatan 2019–2024, prodi, IPK, kontak, alamat).

```bash
python3 generate-seed-mahasiswa.py        # → seed_mahasiswa.sql
scp seed_mahasiswa.sql vm@10.10.0.3:/tmp/  # salin ke DB VM
```

> **Catatan integritas lab:** seluruh data mahasiswa bersifat **sintetis & acak**. Tidak ada identitas nyata (termasuk NIM anggota kelompok) yang dimasukkan ke dalam tabel — repo & lab hanya membaca/menggunakan data sintetis ini.

---

## 4. Kontrol Akses Jaringan

### `pg_hba.conf`
Hanya LMS VM yang boleh autentikasi ke database:

```conf
host    skylearn_corp   skylearn_app   10.10.0.10/32   md5
```

### UFW
```
22/tcp            ALLOW   Anywhere        # SSH manajemen
5432/tcp          ALLOW   10.10.0.10      # PostgreSQL hanya dari LMS VM
5432              DENY    10.10.0.5       # tolak akses langsung dari Kali
```

> Kombinasi `pg_hba.conf` + UFW inilah yang **memaksa** jalur serangan: Kali → LMS (SSTI/RCE) → pivot `psql` → DB. Upaya `psql` langsung dari Kali ke `10.10.0.3` akan ditolak, dan percobaan itu sendiri menjadi sinyal bagi Wazuh.

---

## 5. Telemetri untuk Wazuh (agent 015)

| Sumber | Dipakai mendeteksi |
|--------|---------------------|
| PostgreSQL log | Koneksi dari LMS, query `pgp_sym_decrypt`, dump massal |
| Auditd | Aktivitas shell/forensik di DB VM |
| UFW log | Upaya koneksi ditolak dari host selain LMS |

Detail pipeline & rule ada di **[repo Blue Team](https://github.com/iifianxx/skylearn-incident-demo)**.

---

## 6. Ringkas Alur Build DB VM

```bash
# 1. Set IP statis (netplan) → enp0s8: 10.10.0.3/24
# 2. Jalankan provisioning
sudo bash setup-postgresql-db-vm.sh
# 3. Seed mahasiswa
python3 generate-seed-mahasiswa.py && scp seed_mahasiswa.sql vm@10.10.0.3:/tmp/
# 4. Tanam kredensial di LMS agar bisa dipanen
bash plant-db-creds-on-lms.sh         # dijalankan menuju LMS VM
# 5. Pasang Wazuh agent 015 → Manager  (lihat repo Blue Team)
```
