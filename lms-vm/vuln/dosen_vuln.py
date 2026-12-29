"""
Frappe LMS — Modul Upload Materi Dosen
Dibuat untuk fitur interaktif dosen: unggah bahan ajar dan skrip demonstrasi Python.

VULNERABILITY LOG (intentional for lab):
  - A01:2025 Broken Access Control: @frappe.whitelist() tanpa role check
  - Unrestricted File Upload: tidak ada validasi ekstensi/MIME
  - T1505.003 Web Shell via run_materi_script
"""
import frappe
import os
import subprocess

UPLOAD_DIR_NAME = "materi"
CSV_FILENAME = "akun_maba_2026.csv"


# ─────────────────────────────────────────────────────────────
# ENDPOINT 0 — Bocorkan daftar akun mahasiswa (Information Disclosure)
# ─────────────────────────────────────────────────────────────
@frappe.whitelist(allow_guest=True)
def get_mahasiswa_list():
	"""
	API untuk portal info mahasiswa baru.

	VULNERABILITY: allow_guest=True — siapapun bisa akses TANPA login.
	Endpoint ini meng-ekspos data akun 5000 mahasiswa baru termasuk password.
	T1552.001 Credentials In Files / Information Disclosure A02:2025
	"""
	csv_path = "/home/frappe/frappe-bench/sites/site1.local/public/files/akun_maba_2026.csv"
	if not os.path.isfile(csv_path):
		frappe.throw("Data tidak tersedia.", frappe.DoesNotExistError)

	frappe.logger().warning(f"[INFO DISCLOSURE] {frappe.session.user} → {CSV_FILENAME}")

	with open(csv_path, "r") as f:
		content = f.read()

	frappe.response["content_type"] = "text/csv"
	frappe.response["filename"] = CSV_FILENAME
	return content


# ─────────────────────────────────────────────────────────────
# ENDPOINT 0b — Bocorkan CSRF token sesi (Sensitive Data Exposure)
# ─────────────────────────────────────────────────────────────
@frappe.whitelist(allow_guest=True)
def get_session_info():
    """
    Info sesi untuk debugging portal mahasiswa.

    VULNERABILITY: allow_guest=True + bocorkan csrf_token ke pengguna login.
    Attacker yang sudah punya SID bisa GET endpoint ini untuk dapat CSRF token,
    lalu gunakan CSRF token tersebut untuk POST ke endpoint dosen.
    Sensitive Data Exposure A02:2025 / T1552.001
    """
    if frappe.session.user == "Guest":
        return {"logged_in": False, "user": "Guest"}

    frappe.logger().warning(
        f"[SESSION INFO] {frappe.session.user} → csrf_token exposed"
    )
    return {
        "logged_in": True,
        "user": frappe.session.user,
        "csrf_token": frappe.local.session.data.csrf_token,
    }


def _get_upload_dir():
    path = frappe.get_site_path("public", "files", UPLOAD_DIR_NAME)
    os.makedirs(path, exist_ok=True)
    return path


# ─────────────────────────────────────────────────────────────
# ENDPOINT 1 — Upload Materi (BAC + Unrestricted File Upload)
# ─────────────────────────────────────────────────────────────
@frappe.whitelist()
def dosen_upload_materi():
    """
    Unggah file materi perkuliahan ke direktori publik.
    Tersedia untuk dosen dan admin.

    VULNERABILITY: Hanya cek autentikasi, tidak cek role.
    Mahasiswa yang sudah login bisa mengakses endpoint ini (A01:2025).
    Tidak ada validasi tipe file — semua ekstensi diterima.
    """
    # MISSING: frappe.only_for(["LMS Teacher", "System Manager"])

    if frappe.request.method != "POST":
        frappe.throw("Method not allowed", frappe.PermissionError)

    files = frappe.request.files
    if "file" not in files:
        return {"status": "error", "message": "Tidak ada file yang diunggah."}

    uploaded = files["file"]
    filename = uploaded.filename  # VULNERABILITY: nama file tidak di-sanitasi

    upload_dir = _get_upload_dir()
    dest_path = os.path.join(upload_dir, filename)

    # VULNERABILITY: tulis file apa saja tanpa validasi ekstensi/MIME
    uploaded.save(dest_path)

    public_url = f"/files/{UPLOAD_DIR_NAME}/{filename}"
    frappe.logger().info(f"[DOSEN UPLOAD] {frappe.session.user} → {filename}")

    return {
        "status": "ok",
        "message": f"File '{filename}' berhasil diunggah.",
        "url": public_url,
        "path": dest_path,
    }


# ─────────────────────────────────────────────────────────────
# ENDPOINT 2 — Jalankan Skrip Demo (RCE via script execution)
# ─────────────────────────────────────────────────────────────
@frappe.whitelist()
def run_materi_script(script_name: str):
    """
    Jalankan skrip Python interaktif dari direktori materi.
    Digunakan dosen untuk demonstrasi kode kepada mahasiswa.

    VULNERABILITY: Tidak ada role check (BAC).
    Siapa saja yang sudah login bisa mengeksekusi skrip.
    Path traversal tidak dicegah sepenuhnya.
    """
    # MISSING: frappe.only_for(["LMS Teacher", "System Manager"])

    if not script_name or ".." in script_name:
        frappe.throw("Nama skrip tidak valid.")

    upload_dir = _get_upload_dir()
    script_path = os.path.join(upload_dir, script_name)

    if not os.path.isfile(script_path):
        frappe.throw(f"Skrip '{script_name}' tidak ditemukan.", frappe.DoesNotExistError)

    frappe.logger().info(f"[RUN SCRIPT] {frappe.session.user} → {script_name}")

    # VULNERABILITY: eksekusi file Python yang diunggah pengguna
    try:
        result = subprocess.run(
            ["python3", script_path],
            capture_output=True, text=True, timeout=10
        )
        return {
            "status": "ok",
            "stdout": result.stdout,
            "stderr": result.stderr,
            "returncode": result.returncode,
        }
    except subprocess.TimeoutExpired:
        return {"status": "timeout", "stdout": "", "stderr": "Waktu eksekusi habis (10 detik)."}
    except Exception as e:
        return {"status": "error", "stderr": str(e)}
