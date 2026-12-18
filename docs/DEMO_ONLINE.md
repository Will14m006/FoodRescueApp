# Demo Online via Cloudflare Tunnel (Tanpa Satu Wi-Fi)

Backend Dart di laptop diterbitkan ke internet lewat quick tunnel `trycloudflare.com`.
HP bisa mengakses dari jaringan apa pun (kuota seluler pun jalan).

> **URL quick tunnel bersifat sementara.** URL mati begitu proses `cloudflared`
> dihentikan, dan URL baru akan berbeda setiap kali dijalankan ulang. Untuk
> URL tetap, perlu named tunnel + akun Cloudflare (di luar cakupan dokumen ini).

## URL aktif saat ini

```
https://meal-utilization-theatre-computing.trycloudflare.com
```

Terakhir diverifikasi: 18 Des 2026 — `/health` → `200`, `/foods` → `200`, data
katalog terbaca.

## Langkah menjalankan ulang

### 1. Backend di port 8080

```powershell
cd "D:\Pradita\Semester 5\Pemrograman Mobile\food_rescue_app\backend"
dart run bin/server.dart
```

`HOST` tidak diisi di `.env` → default `0.0.0.0`, jadi siap dijangkau tunnel.
Cek lokal:

```powershell
curl http://127.0.0.1:8080/health
```

### 2. Tunnel

Binary hasil winget tidak masuk PATH. Pakai path lengkap:

```powershell
& "C:\Program Files (x86)\cloudflared\cloudflared.exe" tunnel --url http://localhost:8080 --no-autoupdate
```

Salin baris `https://<acak>.trycloudflare.com` dari output. Biarkan jendela ini
tetap terbuka — menutupnya mematikan tunnel.

Instalasi bila belum ada:

```powershell
winget install --id Cloudflare.cloudflared -e --accept-source-agreements --accept-package-agreements
```

### 3. Uji dari internet

```powershell
curl https://<url-tunnel>/health
# {"status":"ok","service":"food-rescue-backend",...}
```

Kalau `502`, backend belum siap / mati. Kalau `530`, URL tunnel sudah kedaluwarsa.

## Build APK dengan URL tunnel

```powershell
cd "D:\Pradita\Semester 5\Pemrograman Mobile\food_rescue_app\food_rescue_app"
flutter build apk --release --dart-define=API_BASE_URL=https://meal-utilization-theatre-computing.trycloudflare.com
```

Hasil: `build\app\outputs\flutter-apk\app-release.apk`.

Untuk uji cepat tanpa build ulang, jalankan langsung:

```powershell
flutter run --dart-define=API_BASE_URL=https://meal-utilization-theatre-computing.trycloudflare.com
```

## Rilis APK lewat tag (v1.0.1)

### Isi secret sekali saja

```powershell
# butuh GitHub CLI + sudah login
gh secret set API_BASE_URL --body "https://meal-utilization-theatre-computing.trycloudflare.com"
```

Atau manual: repo → **Settings → Secrets and variables → Actions → New repository secret**
→ Name `API_BASE_URL`, Value URL tunnel.

### Picu rilis

```powershell
cd "D:\Pradita\Semester 5\Pemrograman Mobile\food_rescue_app"
git tag v1.0.1
git push origin v1.0.1
```

Workflow `Release APK` menjalankan analyze + test + build release, lalu
mengunggah `app-release.apk` ke GitHub Releases pada tag tersebut.

### Setelah URL tunnel berubah

1. Perbarui secret `API_BASE_URL`.
2. Buat tag baru (mis. `v1.0.2`) — tag lama tidak dibangun ulang.
3. Perbarui URL di dokumen ini.

## Batasan yang perlu diketahui

- Quick tunnel tidak menjamin uptime; cocok untuk demo, bukan produksi.
- Semua trafik melewati Cloudflare, tapi tidak ada SLA.
- Foto menu ikut terkirim karena `UPLOAD_DIR` disajikan lewat `/uploads/<nama>`.
- Laptop harus tetap menyala dan terhubung internet selama demo. Kalau laptop
  dimatikan, gunakan backend Docker di Render/Railway — lihat
  `docs/DEPLOY_ONLINE.md`.
