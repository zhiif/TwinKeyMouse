# Panduan Update & Rilis Versi Baru TwinKey Mouse

Dokumen ini berisi langkah-langkah standar untuk merilis versi baru **TwinKey Mouse** (misalnya dari `1.0.0` ke `1.0.1`) sekaligus memperbarui website dan endpoint cek update di **Vercel** (`https://silentialabs.vercel.app/software/TwinKeyMouse/`).

---

## 1. Naikkan Nomor Versi di Source Code

Misalkan versi baru adalah **`1.0.1`**:

1. **[TwinKeyMouse.ahk](TwinKeyMouse.ahk)**
   - Ubah `global APP_VERSION := "1.0.1"`
2. **[installer/Installer.ahk](installer/Installer.ahk)**
   - Ubah `global APP_VER := "1.0.1"`
3. **Teks Versi di UI (opsional / sesuai kebutuhan):**
   - [ui/index.html](ui/index.html) → `V1.0` / `v1.0.0`
   - [installer/installer.html](installer/installer.html) → `v1.0.0`
   - [installer/uninstaller.html](installer/uninstaller.html) → `v1.0.0`

---

## 2. Build Ulang File `.exe` dengan Ahk2Exe

Buka PowerShell di folder proyek `TwinKeyMouse`, lalu jalankan perintah berikut (ganti `1.0.1` sesuai versi baru):

```powershell
$ahk2exe = ".\_build\Ahk2Exe\Ahk2Exe.exe"
$base    = "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe"
$icon    = ".\assets\logo.ico"

# 1. Compile Uninstaller (jika ada perubahan pada Uninstaller.ahk / uninstaller.html)
& $ahk2exe /in ".\installer\Uninstaller.ahk" /out ".\_build\uninstall.exe" /icon $icon /base $base /silent verbose

# 2. Compile Aplikasi Utama
& $ahk2exe /in ".\TwinKeyMouse.ahk" /out ".\dist\TwinKeyMouse.exe" /icon $icon /base $base /silent verbose

# 3. Compile Setup Installer
& $ahk2exe /in ".\installer\Installer.ahk" /out ".\dist\TwinKeyMouse-Setup-v1.0.1.exe" /icon $icon /base $base /silent verbose
```

> Pastikan semua perintah selesai tanpa error (`ExitCode: 0`).

---

## 3. Perbarui Folder Website (`site\software\TwinKeyMouse\`)

1. **Perbarui file `.exe` di `site\software\TwinKeyMouse\downloads\`:**
   - Hapus installer versi lama (`TwinKeyMouse-Setup-v1.0.0.exe`).
   - Salin `dist\TwinKeyMouse-Setup-v1.0.1.exe` dan `dist\TwinKeyMouse.exe` ke `site\software\TwinKeyMouse\downloads\`.

2. **Perbarui [site/software/TwinKeyMouse/index.html](site/software/TwinKeyMouse/index.html):**
   - Ubah badge versi di navbar (`v1.0.0` → `v1.0.1`).
   - Ubah link & teks tombol `btnDownloadSetup`:
     - `href="./downloads/TwinKeyMouse-Setup-v1.0.1.exe"`
     - `download="TwinKeyMouse-Setup-v1.0.1.exe"`
     - Teks: `Download Installer (v1.0.1) ↓`

3. **Perbarui [site/software/TwinKeyMouse/version.json](site/software/TwinKeyMouse/version.json):**
   ```json
   {
     "version": "1.0.1",
     "url": "https://silentialabs.vercel.app/software/TwinKeyMouse/",
     "downloadUrl": "https://silentialabs.vercel.app/software/TwinKeyMouse/downloads/TwinKeyMouse-Setup-v1.0.1.exe",
     "notes": "Catatan perubahan versi 1.0.1."
   }
   ```

---

## 4. Deploy Ulang ke Vercel

Jalankan dari folder proyek `TwinKeyMouse`:

```powershell
npx -y vercel deploy ".\site" --name silentialabs --prod --yes
```

Setelah selesai, pastikan endpoint publik merespons **HTTP 200**:
- Halaman web: `https://silentialabs.vercel.app/software/TwinKeyMouse/`
- Cek update JSON: `https://silentialabs.vercel.app/software/TwinKeyMouse/version.json`
- File installer: `https://silentialabs.vercel.app/software/TwinKeyMouse/downloads/TwinKeyMouse-Setup-v1.0.1.exe`

---

## 5. Efek di Sisi Pengguna

- Pengguna versi lama yang menekan **Cek Update** di halaman **Tentang** akan melihat popup **"Update Tersedia (v1.0.1)"** dan diarahkan ke `https://silentialabs.vercel.app/software/TwinKeyMouse/`.
- Saat menjalankan installer versi baru, proses `TwinKeyMouse.exe` yang masih berjalan otomatis ditutup, file aplikasi diperbarui, dan pengaturan pengguna di `data\TwinKeyMouse.ini` **tidak tertimpa**.
