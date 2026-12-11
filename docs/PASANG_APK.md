# APK Demo Food Rescue — Cara Pasang di HP

## File

`D:\Pradita\Semester 5\Pemrograman Mobile\food_rescue_app\FoodRescue-Debug.apk`
(160 MB, debug build, sudah tertanam alamat `http://192.168.100.34:8080`)

## Syarat saat demo (urutan wajib)

1. **Nyalakan backend di laptop** — biarkan terminal tetap terbuka:
   ```powershell
   cd "D:\Pradita\Semester 5\Pemrograman Mobile\food_rescue_app\backend"
   dart run bin/server.dart --host 0.0.0.0
   ```
   Tunggu sampai muncul `Food Rescue API siap di http://0.0.0.0:8080`.

2. **HP dan laptop di Wi-Fi yang sama** (`ironman_5G`).
   IP laptop: `192.168.100.34`. Kalau IP berubah, cek `ipconfig` lalu
   **build ulang** APK dengan `--dart-define=API_BASE_URL=http://<IP-baru>:8080`.

3. **Izinkan port 8080 di firewall** (sekali saja).
   Jaringan saat ini terdeteksi **Public**, dan Windows menolak koneksi masuk
   pada profil Public. Dua cara, pilih satu:
   - **Termudah:** Setelan → Jaringan & Internet → Wi-Fi → klik `ironman_5G`
     → Profile jaringan: **Private**.
   - **Cara resmi:** buka PowerShell **sebagai Administrator**, lalu:
     ```powershell
     New-NetFirewallRule -DisplayName "FoodRescue 8080" -Direction Inbound `
       -Action Allow -Protocol TCP -LocalPort 8080 -Profile Private,Domain
     ```

## Memasang APK di HP

1. Salin `FoodRescue-Debug.apk` ke HP:
   - lewat kabel USB (copy ke folder `Download`), atau
   - kirim ke diri sendiri (WhatsApp/Telegram/Google Drive).
2. Di HP, buka aplikasi **Files / File Manager** → ketuk `FoodRescue-Debug.apk`.
3. Muncul "Untuk keamanan, ponsel ini diblokir…" → **Setelan** → aktifkan
   **Izinkan dari sumber ini** untuk aplikasi File Manager.
4. Kembali → **Instal** → **Buka**.
5. Kalau Play Protect muncul: **Instal tetap**.

Nama aplikasi di layar: **food_rescue_app**. Package: `id.ac.pradita.foodrescue`.

## Login demo (password semua: `DemoFood123`)

| Peran   | Email                 |
|---------|-----------------------|
| Pembeli | `buyer@foodrescue.id` |
| Toko    | `toko@foodrescue.id`  |
| Admin   | `admin@foodrescue.id` |

## Uji cepat di HP sebelum presentasi

1. Buka browser HP → `http://192.168.100.34:8080/health`
   → harus muncul `{"status":"ok",...}`.
   Kalau gagal: firewall/jaringan belum benar (langkah 3 di atas).
2. Buka aplikasi → login pembeli → katalog muncul.

## Kalau APK ini "too large"

160 MB karena build **debug**. Untuk file kecil pakai release nanti:
`flutter build apk --release --split-per-abi` (perlu keystore, lihat
`docs/PRESENTASI_DEMO.md`). Untuk demo lokal, debug sudah cukup.

## Build ulang cepat

```powershell
cd "D:\Pradita\Semester 5\Pemrograman Mobile\food_rescue_app\food_rescue_app"
flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.100.34:8080
```

Catatan build: `android/gradle.properties` kini mematikan cache inkremental
Kotlin (`kotlin.incremental=false`). Penyebabnya cache pub di drive C sementara
proyek di drive D, yang membuat Kotlin gagal menghitung path relatif
("different roots"). Build jadi lebih lambat, tapi stabil.
