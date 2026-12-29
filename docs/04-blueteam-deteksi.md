# 04 — Blue Team: Deteksi dengan Wazuh SIEM (21 Rules)

Setiap langkah di [playbook Red Team](03-redteam.md) dideteksi oleh Wazuh menggunakan logika **Parent Rule → Child Rule**. Halaman ini selaras dengan repo tim **[skylearn-incident-demo](https://github.com/iifianxx/skylearn-incident-demo)** (sudut pandang SOC lengkap + 67 screenshot bukti).

> **Tiket insiden `INC-20261214-001`** (Senin, 14 Desember 2026 ~14:05 WIB): mahasiswa tidak dapat login SkyLearn LMS (*"Email atau kata sandi salah"*) dan data akademik hilang. Investigasi dari sisi SOC via **Wazuh SIEM** + akuisisi forensik 2-VM, kerangka **NIST SP 800-61 Rev. 3**.

---

## 1. Peta Aset & Telemetri

| Aset | IP Lab | Sumber log aktif |
|------|--------|------------------|
| **LMS-VM** | `192.168.43.159` / `10.10.0.10` | Nginx access, WAF ModSecurity (`waf-audit.log`), Auditd, Bash Trap, Firewall egress, Suricata (`eve.json`), Wazuh FIM, MariaDB Audit |
| **DB-VM** | `10.10.0.3` (`skylearn_corp`) | PostgreSQL (`pglog`), Suricata |
| **Wazuh SIEM** | index `wazuh-alerts-*` | Korelasi Parent→Child rule |

### Parent Rule (sumber) → Child Rule (klasifikasi)

| Parent Rule | Sumber |
|-------------|--------|
| `31100/31101/31104/31108`, `31151` | Nginx access (bawaan Wazuh) |
| `100011` | WAF ModSecurity audit (JSON) |
| `100012/100013`, `80700` | Auditd |
| `100014/100015` | Bash Trap |
| `100016` | PostgreSQL log |
| `100017` | MariaDB audit |
| `4100` | Firewall egress |
| `86601` | Suricata IDS |
| `550/554` | Wazuh FIM (file berubah / baru) |

> Prinsip: Parent Rule menangkap telemetri mentah (sering Level 0). Child Rule menyaring pola spesifik serangan dan menaikkan level alert.

---

## 2. Investigasi Berurutan — Filter DQL per Fase

Set Time Picker Wazuh Discover ke **`Dec 14, 2026 @ 13:15 — 14:10 WIB`**.

```text
# Fase 1 — Reconnaissance & Information Disclosure
rule.id:(100100 OR 100101 OR 100103 OR 100104 OR 100105 OR 100106 OR 100107 OR 100108 OR 100109 OR 100116)

# Fase 2 & 3 — Initial Access & Broken Access Control
rule.id:(100201 OR 100202 OR 100300 OR 100301)

# Fase 4 — SSTI Jinja2 & Reverse Shell RCE
rule.id:(100401 OR 100402 OR 100403)

# Fase 5 & 6 — Post-Exploitation, Persistence, DB Dump
rule.id:(100501 OR 100502 OR 100503 OR 100601 OR 100602)

# Fase 7 — Staging, Ransomware, Exfiltration, Destruction, Cover Tracks
rule.id:(100701 OR 100702 OR 100703 OR 100704 OR 100705 OR 100706)
```

---

## 3. Rincian 21 Rule Deteksi

| # | Rule | Lvl | Deteksi | Jalur log (Parent) | MITRE |
|---|------|-----|---------|--------------------|-------|
| 01 | **100109** | 10 | Nmap HTTP probe (`Nmap Scripting Engine`) | Nginx, WAF (100011) | T1595.002 |
| 02 | **100103** | 8 | WhatWeb fingerprinting | Nginx, WAF | T1595.002 |
| 03 | **100104** | 10 | Nikto (nama tool + path uji `/etc/passwd`, `../../`) | Nginx (31104), WAF | T1595.002 |
| 04 | **100105** | 10 | Gobuster dir brute-force (UA + 404 beruntun 31151) | Nginx, WAF | T1595.003 |
| 05 | **100106** | 10 | ffuf API fuzzing (`Fuzz Faster U Fool`) | Nginx, WAF | T1595.003 |
| 06 | **100107** | 10 | Info disclosure `get_lms_settings` *(CWE-200)* | Nginx | T1589.001 |
| 07 | **100202** | 12 | Initial Access: login sukses **berkorelasi** dgn 100107 (IP sama, ≤1 jam) | Nginx (100201) | T1078, T1589.001 |
| 08 | **100301** | 13 | BAC mass assignment (`roleId 10701/10702`) *(CWE-285)* | WAF (100011) | T1098 |
| 09 | **100401** | 14 | SSTI Jinja2 (`{{7*7}}`, `__class__`/`Popen`/`lipsum`, CRS 934180/934200) *(CVE-2019-8341)* | Nginx, WAF | T1190, T1059.006 |
| 10 | **100402** | 15 | Reverse shell/RCE (`/dev/tcp/`, HEX, egress→`10.10.0.5`, Suricata) | Auditd, Bash Trap, FW (4100), Suricata | T1059.004 |
| 11 | **100501** | 9 | Post-exploit recon (`whoami/id/uname/ss/...`) | Auditd, Bash Trap | T1033, T1082 |
| 12 | **100502** | 12 | Credential harvest `site_config.json` *(CWE-312)* | Auditd, Bash Trap, FIM (550) | T1552.001 |
| 13 | **100503** | 13 | Persistence crontab (bukan `-r`) | Auditd, Bash Trap, FIM (554) | T1053.003 |
| 14 | **100601** | 12 | MariaDB dump `tabUser`/`__Auth` (tanpa WHERE) | Auditd, Bash Trap, MariaDB (100017) | T1005, T1555 |
| 15 | **100602** | 13 | PostgreSQL pivot/dump ke `10.10.0.3` *(CWE-284)* | Auditd, Bash Trap, PG (100016), Suricata | T1021, T1005 |
| 16 | **100701** | 12 | Data staging/arsip di `/tmp` (`tar/gzip`, `.sql/.enc`) | Auditd, Bash Trap, FIM (554) | T1560.001, T1074.001 |
| 17 | **100702** | 15 | Ransomware OpenSSL (`openssl enc`, `pass:`) | Auditd, Bash Trap | T1486 |
| 18 | **100703** | 15 | Exfiltration port **5555** (`/dev/tcp/<h>/5555`, DPT=5555) | Auditd, Bash Trap, FW (4100), Suricata | T1041 |
| 19 | **100704** | 15 | DB destruction `TRUNCATE`/`DELETE` | Auditd, Bash Trap, PG, MariaDB | T1485 |
| 20 | **100705** | 15 | Ransom note (`RANSOM_NOTE`, `YOUR DATA HAS BEEN ENCRYPTED`) | Auditd, Bash Trap, FIM (554/550) | T1486 |
| 21 | **100706** | 13 | Anti-forensics (`history -c`, `> *.log`, `crontab -r`, `rm /tmp`) | Auditd, Bash Trap | T1070.003, T1070.002 |

---

## 4. Contoh Rule — Korelasi Attack Chain (100202)

Login berhasil biasa (`100201`) hanya Level 5. Namun jika **didahului** akses `get_lms_settings` (`100107`) dari IP yang sama dalam 1 jam, Child Rule `100202` menaikkannya ke **Level 12** — membuktikan kredensial bocor benar-benar dipakai untuk Initial Access.

```xml
<rule id="100202" level="12" timeframe="3600">
  <if_sid>100201</if_sid>
  <if_matched_sid>100107</if_matched_sid>
  <same_source_ip />
  <description>Attack Chain: leaked-credential login (Initial Access)</description>
  <mitre><id>T1078</id><id>T1589.001</id></mitre>
  <group>attack_chain,initial_access,</group>
</rule>
```

### Contoh Rule — Reverse Shell (100402, Level 15)
Menyatukan 4 lapis telemetri (kernel Auditd, shell Bash Trap, firewall egress, Suricata IDS) dan menerjemahkan argumen HEX Auditd (`2F6465762F746370` = `/dev/tcp`). Mengecualikan pola crontab & port 5555 agar tidak bentrok dengan rule Persistence (100503) & Exfiltration (100703).

---

## 5. Operasional

```bash
# Restart Manager setelah ubah rule (di host Wazuh Manager)
docker exec single-node-wazuh.manager-1 /var/ossec/bin/wazuh-control restart
# Verifikasi: Security Events → rule.id:100401 (SSTI), rule.id:100704 (destruction)
```

**Catatan pengelolaan `local_rules.xml`:** edit dengan Python/manual (jangan `sed`/`cat >`), jaga ID unik, versi agent = Manager. Salinan rule skenario tersedia di [`lms-vm/wazuh/wazuh_rules_serangan2.xml`](../lms-vm/wazuh/wazuh_rules_serangan2.xml).

➡️ Lanjut ke respons insiden: **[05-blueteam-respons.md](05-blueteam-respons.md)**.
