# Panduan Demo di HP + Laptop (Tanpa Supabase / Cloudflare Tunnel)

Demo hanya butuh: **1 laptop** (backend + browser) dan **1 HP** (APK), di
**Wi-Fi yang sama**. Tidak ada layanan cloud, tidak ada tunnel.

```
[ HP: APK Flutter ]  --Wi-Fi--\
                                >-- [ Laptop: 192.168.100.34:8080 -> backend Dart (SQLite) ]
[ Laptop: Chrome ]   -----------/
```

## 0. Sekali di awal (persiapan di rumah)

```powershell
cd "D:\Pradita\Semester 5\Pemrograman Mobile\food_rescue_app"

# 1. Data demo (admin, buyer, toko, menu, voucher). Aman dijalankan berulang.
cd backend
dart run tool/seed.dart            # password admin diminta interaktif
cd ..

# 2. APK debug yang menunjuk ke IP LAN laptop
cd food_rescue_app
flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.100.34:8080
```

Hasil: `food_rescue_app\build\app\outputs\flutter-apk\app-debug.apk`.
Salin ke HP (kabel USB / Google Drive WA sendiri). APK debug boleh HTTP polos
(`android/app/src/debug/AndroidManifest.xml` sudah `usesCleartextTraffic="true"`).

**Kalau IP laptop berubah** (cek: `ipconfig` → baris Wi-Fi `IPv4 Address`),
**build ulang** APK dengan IP baru. IP ditanam saat build, bukan diatur di app.

Akun demo (password semua `DemoFood123`):

| Peran   | Email                |
|---------|----------------------|
| Admin   | `admin@foodrescue.id` |
| Toko    | `toko@foodrescue.id`  |
| Pembeli | `buyer@foodrescue.id` |

## 1. Di ruang presentasi (urutan ini)

**Langkah 1 — nyalakan backend, dengarkan di semua antarmuka Wi-Fi:**

```powershell
cd "D:\Pradita\Semester 5\Pemrograman Mobile\food_rescue_app\backend"
dart run bin/server.dart --host 0.0.0.0
```

Cek `http://127.0.0.1:8080/health` → `{"status":"ok"}`.
Cek dari HP: buka browser HP ke `http://192.168.100.34:8080/health`.

`Error: errno = 10048` = port 8080 dipakai proses lain:
`Get-NetTCPConnection -State Listen -LocalPort 8080` lalu hentikan prosesnya.

**Langkah 2 — Windows Defender Firewall:** saat muncul dialog, izinkan
**Private networks**. Kalau HP tetap "Tidak bisa terhubung":

```powershell
# jalankan sekali sebagai Administrator
netsh advfirewall firewall add rule name="FoodRescue 8080" dir=in action=allow protocol=TCP localport=8080
```

**Langkah 3 — laptop (Chrome, window kiri, untuk peran toko/admin):**

```powershell
cd "D:\Pradita\Semester 5\Pemrograman Mobile\food_rescue_app\food_rescue_app"
flutter run -d chrome --web-port=5000
```

`--web-port=5000` wajib: `backend/.env` sudah berisi
`CORS_ORIGINS=http://localhost:5000`. Port lain → browser memblokir API.

**Langkah 4 — HP:** buka `app-debug.apk`, login `buyer@foodrescue.id`.
HP = **pembeli**, laptop = **toko/admin**. Dua layar berdampingan supaya alur
pesanan terlihat bolak-balik.

## 2. Cadangan kalau HP/Wi-Fi bermasalah

- **Tanpa HP:** buka Chrome kedua ke `http://localhost:5000` → login
  buyer. (Tampilan Android tanpa device = jendela Chrome diperkecil.)
- **Tanpa jaringan sama sekali:** `flutter run -d chrome --web-port=5000`
  dengan backend default `127.0.0.1` tetap jalan; semua data ada di SQLite lokal.
- **Emulator Android** (kalau ada): `flutter run -d emulator-5554` tanpa
  `--dart-define` → otomatis `http://10.0.2.2:8080`.

## 3. Setelah demo

- Jangan commit `backend/.env`, `backend/data/`, APK.
- Kalau data demo berubah drastis: `dart run tool/seed.dart` lagi, atau hapus
  `backend/data/food_rescue.db` lalu seed ulang (data lama hilang).
