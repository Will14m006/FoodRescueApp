# Arsitektur & Isi Repo — Catatan untuk Presentasi

Dokumen ini untuk **kamu**, pembicara. Isinya: repo ini apa saja, folder
penting, bagaimana satu ketukan di HP berakhir di SQLite, dan riwayat
pengerjaan P1–P20 yang bisa kamu ceritakan.

---

## 1. Gambaran 30 detik

Aplikasi dua bagian:

| Bagian | Teknologi | Peran |
|--------|-----------|-------|
| `food_rescue_app/` | Flutter + Riverpod + drift | Aplikasi HP & web (pembeli, toko, admin) |
| `backend/` | Dart + shelf + drift + SQLite | Server HTTP: aturan bisnis, keamanan, data |

Satu bahasa (**Dart**) untuk dua sisi. Tidak ada serverless/cloud: server
adalah satu proses `dart run` yang membuka satu file `data/food_rescue.db`.

Angka: **47 commit**, **70 file Dart di klien**, **25 file Dart di server**,
**232 tes backend + 121 tes Flutter** — semuanya lulus.

---

## 2. Isi repo, folder demi folder

```
food_rescue_app/            (root repo)
├── README.md               gambaran proyek, tech stack, cara jalan
├── Architecture.md         aturan penulisan kode, entitas, fitur per sesi
├── docs/                   catatan per tahap: BACKEND_SESI_1..6, P4..P20,
│                           PRESENTASI_DEMO.md, SKENARIO_DEMO.md, UAT, slides
│   └── screenshots/        tangkapan layar P8 (bisa dipakai di slide)
├── backend/                server Dart
└── food_rescue_app/        aplikasi Flutter
```

### `backend/`

```
bin/server.dart       titik masuk: baca .env, buka DB, serve --host --port
lib/
├── app.dart          rangkai pipeline middleware + router (urutan penting)
├── config.dart       baca .env: JWT_SECRET (wajib), PORT, CORS_ORIGINS, bcrypt
├── auth/             jwt_service, password_hasher (bcrypt), login_throttle,
│                     auth_middleware (authGuard per peran)
├── db/database.dart  tabel drift: users, merchants, surplus_foods, orders,
│                     order_items, promos, dan query yang dipakai route
├── middleware/       api_response (ok/error), cors, security_headers,
│                     access_log, pagination, date_range (P20)
├── orders/           pickup_code (RESCUE-XXXXXXXX, Random.secure)
├── promos/           promo_engine: voucher mana yang layak untuk checkout
├── media/            photo_store + uploads_handler (foto menu)
└── routes/           satu file per area:
    router.dart       /health + mount semua route
    auth_routes.dart  register, login, me, PATCH me, ganti password
    food_routes.dart  GET /foods (katalog), CRUD makanan, foto
    merchant_routes.dart  PUT/GET /merchants/me, /me/foods, /me/stats
    order_routes.dart orders: create, estimate, list, accept, ready,
                      complete, cancel, pay
    admin_routes.dart /admin/stats, users, foods, orders, promos, merchants
    mappers.dart      model DB -> JSON (satu tempat, tidak bocor passwordHash)
test/                 16 file: auth, checkout, order, admin, cors, P20, dst.
tool/seed.dart        buat akun demo + menu + voucher (dijalankan manual)
.env.example          template konfigurasi (yang di-commit, bukan .env)
```

### `food_rescue_app/` (Flutter)

```
lib/
├── main.dart         runApp + ProviderScope
├── core/
│   ├── config/api_config.dart   alamat backend (--dart-define API_BASE_URL)
│   ├── network/api_client.dart  SATU jalur HTTP: token, timeout, error JSON
│   ├── network/api_exception.dart  ApiException + userFacingError()
│   ├── storage/                 secure token (flutter_secure_storage)
│   ├── theme/, ui/, utils/      warna, spasi, tipografi, format Rupiah
├── models/           User, SurplusFood, Order, dll. (fromJson)
├── repositories/     panggilan API per domain (auth, katalog, order,
│                     merchant, admin, profil) — tanpa widget
├── providers/        RIVERPOD: bedeng state & cache per domain
│                     (auth, cart, checkout, catalog, orders, merchant,
│                      admin, date_range, location, camera)
├── routes/app_routes.dart      rute bernama
├── screens/          satu layar = satu file (login, dashboard, cart,
│                     checkout, orders, voucher, dashboard merchant,
│                     dashboard admin + tab admin/)
└── widgets/          kartu, dock, date_range_bar, qris_sheet, dst.
test/                 16 file widget/unit test
android/              AndroidManifest (izin GPS, kamera, allowBackup=false),
                      debug/AndroidManifest (cleartext HTTP untuk demo)
web/                  build web untuk laptop
```

---

## 3. Alur data: satu ketukan → satu baris tabel

Contoh: tombol **Bayar** di checkout.

```
[Widget] checkout_screen.dart
   |  onPressed -> ref.read(checkoutProvider.notifier).pay()
[Provider] providers/checkout_provider.dart   (Riverpod state)
   |  panggil repository, simpan status loading/error/sukses
[Repository] repositories/order_repository.dart
   |  api.request(POST /orders/<id>/pay, token: ...)
[ApiClient] core/network/api_client.dart
   |  tambah header Authorization + timeout -> HTTP
=============== batas jaringan (Wi-Fi) ===============
[Middleware] backend/lib/app.dart
   |  SecurityHeaders -> CORS -> accessLog -> errorHandler
[Auth] auth_middleware.authGuard  (cek JWT, cek peran, cek akun aktif)
[Route] routes/order_routes.dart   (validasi input, aturan bisnis)
[DB] drift -> SQLite  backend/data/food_rescue.db
   |  UPDATE orders SET status='pending' WHERE id=... AND buyerId=...
[Balik] JSON {order: {...}} -> ApiClient -> Repository -> Provider -> Widget
```

Aturan yang membuat alur ini rapi:

1. **Widget tidak pernah memanggil HTTP.** Widget → Provider → Repository →
   `ApiClient`. Satu pintu masuk jaringan, jadi token, timeout, dan
   penerjemahan error diatur sekali.
2. **Server tidak percaya klien.** Harga, ongkir, potongan voucher, kuota,
   dan kode pickup dihitung/diperiksa di server. Klien hanya menampilkan.
3. **Error bermakna.** Server selalu balas `{error:{code,message}}`.
   Klien memakai `userFacingError()` yang hanya menampilkan pesan aman;
   exception lain jadi "Terjadi kendala. Coba lagi sebentar."

---

## 4. Diagram arsitektur (untuk slide 3)

```
+----------------------------+        +----------------------------+
|  FLUTTER APP               |        |  DART BACKEND (shelf)      |
|  Android APK / Chrome      |        |  dart run bin/server.dart  |
|                            |        |                            |
|  screens/  (UI)            |        |  app.dart                  |
|      |  Riverpod           |        |   SecurityHeaders          |
|  providers/ (state)        |  HTTP  |   CORS                     |
|      |                     | -----> |   accessLog                |
|  repositories/             |  JSON  |   errorHandler             |
|      |                     |        |   routes/ (auth, foods,    |
|  core/network/ApiClient    |        |     orders, merchants,     |
|      | JWT bearer          |        |     admin)                 |
|  core/storage (Keystore)   |        |   authGuard (JWT + peran)  |
+----------------------------+        |   promos/promo_engine      |
                                      |      |                     |
                                      |   drift -> SQLite          |
                                      |   data/food_rescue.db      |
                                      +----------------------------+
```

Middleware urut dari luar: `SecurityHeaders` → `Cors` → `accessLog` →
`errorHandler` → `router`. Itu sebabnya respons error pun tetap punya header
keamanan.

---

## 5. Keamanan — siap ditanya penguji

| Ancaman | Mitigasi di repo |
|---------|------------------|
| Password dicuri | bcrypt cost 12 (`auth/password_hasher.dart`) |
| Token dicuri dari HP | disimpan di Keystore/Keychain (`flutter_secure_storage`), `allowBackup=false` |
| Brute force login | `login_throttle.dart` per email+IP |
| Akses lintas peran | `authGuard(roles: ...)` di setiap route; admin tidak bisa dibuat via HTTP |
| Manipulasi harga | total dihitung ulang di server; `POST /orders/estimate` hanya pratinjau |
| Kebocoran data | `mappers.dart` tidak pernah mengeluarkan `passwordHash`/token orang lain; `pickupCode` hanya setelah selesai |
| Kode pickup ditebak | `Random.secure`, 8 karakter, alfabet tanpa 0/O/1/I/L |
| Web: request lintas origin | `CORS_ORIGINS` eksplisit (bukan `*`) |
| Rahasia di repo | `.gitignore` menolak semua `.env`, `*.db`, `*.pem`, `key.properties` |
| Log berisi data pribadi | `LOG_SQL=false`, access log tanpa body; test `access_log_test.dart` |

---

## 6. Riwayat pengerjaan (bahan cerita "dari awal sampai sekarang")

**Sesi 1–6 (backend dibangun dari nol):** desain tabel, auth JWT, CRUD
makanan, pesanan, admin, seed. Setiap sesi punya catatan di
`docs/BACKEND_SESI_*.md`.

**P4 — State management:** dua fitur (katalog, pemesanan) dengan enam kondisi
UI: loading, data, kosong, error + retry, validasi form, loading submit.

**P5 — Data lokal:** pesanan tersimpan di perangkat via SharedPreferences.

**P6 — Integrasi API:** semua data dari server, bukan dummy.

**P7 — MVP + 4 fitur lanjutan:** GPS (titik jemput terdekat), kamera
(bukti pengambilan), notifikasi, sensor; lengkap dengan penanganan izin
ditolak.

**P8 — UX & responsif:** dashboard HP/laptop, banner lokasi, snakbar,
tangkapan layar di `docs/screenshots/`.

**P9 — Refactor:** formatter Rupiah terpusat (dulu tiga versi berbeda).

**P10 — Review aplikasi orang lain:** menemukan 3 masalah UI (catatan di
`docs/P10_*`).

**P11–P12 — Keamanan penyimpanan:** identifikasi risiko, pindahkan token ke
Keystore, matikan backup Android.

**P13 — Review proyek sendiri:** keranjang multi-item, checkout, QRIS
simulasi, promo, riwayat.

**P14 — Perbaikan demo:** error merah diganti `userFacingError()`, alamat
tidak ter-reset, alur pesanan terima → siap → konfirmasi.

**P15–P19 — Poles berdasarkan uji coba:** voucher gaya GoFood (kode tak
dipakai), mojibake, telepon wajib, CORS `PUT` (bug "tidak bisa terhubung" saat
simpan alamat toko), overflow tombol, registrasi publik hanya pembeli,
tombol tangguhkan admin macet.

**P20 — Filter periode:** `?from`/`?to` di statistik & daftar pesanan, chip
`Hari ini / 7 hari / Bulan ini / Bulan lalu / Pilih tanggal` di dashboard
admin & toko.

---

## 7. Naskah singkat per slide (30–60 detik tiap bagian)

- **Masalah:** "Toko membuang makanan layak makan tiap tutup. Pembeli mencari
  harga murah. Keduanya tidak bertemu. Aplikasi ini menjembatani: toko
  mengunggah sisa, pembeli memesan dengan diskon dan mengambil/antar."
- **Pengguna:** 3 peran — **pembeli** (mahasiswa/pekerja hemat), **toko**
  (warung/bakery), **admin** (pengawas platform).
- **Fitur:** tunjukkan tabel target vs hasil, lalu sebut yang **tidak**
  dikerjakan (integrasi payment gateway asli, notifikasi push server) —
  jujur lebih aman.
- **Arsitektur:** gambar diagram, bilang satu kalimat: "Widget → Riverpod →
  Repository → ApiClient → shelf router → SQLite", dan "semua aturan bisnis
  ada di server".
- **Demo:** jalankan sesuai `SKENARIO_DEMO.md`; sisipkan **satu kegagalan**
  (voucher terkunci atau kode pickup salah).
- **UAT:** sebut nama penguji, skenario, satu temuan penting (mis. CORS `PUT`
  atau tombol tangguhkan), dan apa yang terjadi kalau tidak ditutup.
