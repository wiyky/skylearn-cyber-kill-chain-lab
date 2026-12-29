# DB VM Setup (10.10.0.3)

## Spesifikasi VM
- OS: Ubuntu Server 22.04 LTS
- IP: 10.10.0.3 (Host-Only Network #5)
- RAM: 2GB (cukup untuk MariaDB)
- Username: vm2 (atau sesuai setup)

## Langkah Setup

### 1. Buat VM di VirtualBox
- Base Memory: 2048 MB
- Network: Host-Only Adapter #5 (10.10.0.3)
- Storage: 20GB

### 2. Set IP Statis di VM
```bash
sudo nano /etc/netplan/00-installer-config.yaml
```
```yaml
network:
  ethernets:
    enp0s3:
      dhcp4: no
      addresses: [10.10.0.3/24]
      gateway4: 10.10.0.1
  version: 2
```
```bash
sudo netplan apply
```

### 3. Jalankan Setup Script
```bash
scp setup-db-vm.sh vm2@10.10.0.3:/home/vm2/
ssh vm2@10.10.0.3
sudo bash setup-db-vm.sh
```

### 4. Plant Credential di LMS VM
```bash
scp plant-db-creds-on-lms.sh vm1@10.10.0.10:/home/vm1/
ssh vm1@10.10.0.10
bash /home/vm1/plant-db-creds-on-lms.sh
```

## Credentials
| Item | Value |
|------|-------|
| DB Root Password | `R00tDB@BSSN2026` |
| DB Name | `skylearn_corp` |
| DB User (dari LMS) | `skylearn_app` |
| DB Pass | `SkyL3arn@ppP4ss` |

## Firewall Rules
- Port 22 (SSH): Allow all
- Port 3306 (MariaDB): Allow ONLY dari 10.10.0.10
- Port lain: Deny

## Attack Path
1. Attacker RCE di LMS (10.10.0.10) via SSTI
2. `cat /home/vm1/app-config.json` → dapat creds DB VM
3. `mysql -h 10.10.0.3 -u skylearn_app -pSkyL3arn@ppP4ss skylearn_corp`
4. Dump data: `mysqldump skylearn_corp > /tmp/data_dump.sql`
5. Ransomware sim: encrypt files di DB VM
