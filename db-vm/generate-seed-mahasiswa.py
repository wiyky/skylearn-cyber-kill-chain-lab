#!/usr/bin/env python3
"""
Generate seed_mahasiswa.sql — 5000 data mahasiswa sintetis Universitas XYZ
Output: /tmp/seed_mahasiswa.sql (jalankan di DB VM)
"""
import random
import string
from datetime import date, timedelta

NAMA_DEPAN = [
    "Ahmad", "Budi", "Cahya", "Dian", "Eka", "Fajar", "Gilang", "Hendra",
    "Indra", "Joko", "Kevin", "Lina", "Maya", "Nanda", "Oki", "Putri",
    "Reza", "Sari", "Toni", "Umar", "Vina", "Wahyu", "Xena", "Yudi", "Zara",
    "Aditya", "Bagas", "Cindy", "Dafa", "Elsa", "Fika", "Gunawan", "Hani",
    "Irfan", "Jihan", "Krisna", "Laila", "Mira", "Niko", "Obi", "Prita",
    "Rafli", "Silvia", "Tara", "Udin", "Vino", "Wulan", "Yoga", "Zahra",
]

NAMA_BELAKANG = [
    "Santoso", "Wijaya", "Kusuma", "Pratama", "Rahayu", "Sari", "Putra",
    "Dewi", "Nugroho", "Utama", "Wibowo", "Susanto", "Hidayat", "Setiawan",
    "Purnomo", "Suryadi", "Hartono", "Siregar", "Nasution", "Lubis",
    "Situmorang", "Tambunan", "Simbolon", "Panjaitan", "Sirait", "Sihombing",
    "Malau", "Simanullang", "Hutabarat", "Nainggolan", "Sagala", "Napitupulu",
    "Manurung", "Pardosi", "Silaban", "Butarbutar", "Damanik", "Sinaga",
    "Gultom", "Pasaribu", "Purba", "Siagian", "Tarigan", "Sembiring",
    "Karo", "Ginting", "Perangin", "Barus", "Sitepu", "Bangun",
]

PRODI = [
    ("Teknik Informatika", "Fakultas Teknik"),
    ("Sistem Informasi", "Fakultas Teknik"),
    ("Keamanan Siber", "Fakultas Teknik"),
    ("Ilmu Komputer", "Fakultas Sains"),
    ("Matematika", "Fakultas Sains"),
    ("Manajemen", "Fakultas Ekonomi"),
    ("Akuntansi", "Fakultas Ekonomi"),
    ("Hukum", "Fakultas Hukum"),
    ("Ilmu Komunikasi", "Fakultas Sosial"),
    ("Psikologi", "Fakultas Psikologi"),
]

def random_date(start_year=1998, end_year=2006):
    start = date(start_year, 1, 1)
    end = date(end_year, 12, 31)
    delta = (end - start).days
    return start + timedelta(days=random.randint(0, delta))

def random_nim(angkatan):
    return f"{angkatan}{random.randint(10000, 99999)}"

def random_ipk():
    return round(random.uniform(2.00, 4.00), 2)

def random_phone():
    prefix = random.choice(["0812", "0813", "0821", "0822", "0851", "0852", "0878", "0896"])
    return prefix + "".join([str(random.randint(0, 9)) for _ in range(8)])

def escape_sql(s):
    return s.replace("'", "''")

rows = []
angkatan_list = [2019, 2020, 2021, 2022, 2023, 2024]

for i in range(1, 5001):
    nama_depan = random.choice(NAMA_DEPAN)
    nama_belakang = random.choice(NAMA_BELAKANG)
    nama = f"{nama_depan} {nama_belakang}"
    angkatan = random.choice(angkatan_list)
    nim = random_nim(angkatan)
    prodi, fakultas = random.choice(PRODI)
    email = f"{nama_depan.lower()}.{nim}@student.unixyz.ac.id"
    no_telp = random_phone()
    ipk = random_ipk()
    tgl_lahir = random_date()
    alamat = f"Jl. {random.choice(NAMA_BELAKANG)} No.{random.randint(1,100)}, {random.choice(['Jakarta','Bandung','Surabaya','Medan','Makassar','Yogyakarta','Semarang','Palembang'])}"
    status = random.random() > 0.05  # 95% aktif

    rows.append(
        f"('{escape_sql(nim)}', '{escape_sql(nama)}', '{escape_sql(prodi)}', "
        f"'{escape_sql(fakultas)}', {angkatan}, '{escape_sql(email)}', "
        f"'{no_telp}', {ipk}, {'true' if status else 'false'}, "
        f"'{escape_sql(alamat)}', '{tgl_lahir}')"
    )

# Write SQL file
import os
script_dir = os.path.dirname(os.path.abspath(__file__))
output = os.path.join(script_dir, "seed_mahasiswa.sql")
with open(output, "w") as f:
    f.write("-- Seed data 5000 mahasiswa Universitas XYZ\n")
    f.write("-- Generated for SkyLearn Lab\n\n")
    f.write("TRUNCATE TABLE seed_lab_data RESTART IDENTITY CASCADE;\n\n")
    f.write("INSERT INTO seed_lab_data (nim, nama, program_studi, fakultas, angkatan, email, no_telp, ipk, status_aktif, alamat, tanggal_lahir) VALUES\n")

    chunk_size = 100
    for j in range(0, len(rows), chunk_size):
        chunk = rows[j:j+chunk_size]
        f.write(",\n".join(chunk))
        if j + chunk_size < len(rows):
            f.write(";\n\nINSERT INTO seed_lab_data (nim, nama, program_studi, fakultas, angkatan, email, no_telp, ipk, status_aktif, alamat, tanggal_lahir) VALUES\n")
        else:
            f.write(";\n")

print(f"[+] Generated {len(rows)} rows → {output}")
print(f"[+] Copy ke DB VM: scp \"{output}\" vm1@10.10.0.3:/tmp/seed_mahasiswa.sql")
