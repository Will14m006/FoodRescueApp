# P16 — Perbaikan Merchant & CORS

## 1. "Periksa koneksi" saat menyimpan alamat toko

Penyebab: middleware CORS mendaftar metode

```
GET, POST, PATCH, DELETE, OPTIONS
```

`PUT` **tidak ada**. Menyimpan profil toko memakai `PUT /merchants/me`
(`saveProfile`), jadi preflight `OPTIONS` dari browser tidak mengizinkan
`PUT`. Browser memblokir request sebelum terkirim, `http` melempar
`ClientException`, dan `ApiClient` menerjemahkannya menjadi "Tidak bisa
terhubung. Periksa koneksi internet lalu coba lagi."

Perbaikan: `backend/lib/middleware/cors.dart` → `_methods` kini memuat `PUT`.
Tes regresi ditambahkan di `backend/test/cors_test.dart`
(`preflight mengizinkan PUT`).

Gejala hanya muncul di build web (Chrome/Edge); klien Android tidak memakai
CORS, jadi bug ini tidak terlihat di sana.

## 2. Mendaftar sebagai merchant dari halaman login

Server (`_selfServiceRole`) dan repository klien sudah menerima `role:
merchant`; tidak ada perubahan alur. Masalahnya UX: chip "Daftar sebagai"
berada **di bawah** field password. Di layar kecil/keyboard aktif, chip itu
tidak terlihat sehingga terkesan hanya bisa mendaftar sebagai pembeli.

Perbaikan di `lib/screens/login_screen.dart`: pilihan peran dipindah ke
**paling atas** form daftar, sebelum Nama/Telepon/Email/Password.

Alur lengkap merchant: Daftar (peran Merchant) → dashboard menampilkan form
"Profil toko" → `PUT /merchants/me` membuat toko.

## 3. Bug lain yang ikut diperbaiki

- `merchant_dashboard_screen`: form setup toko dibungkus
  `SingleChildScrollView`. Sebelumnya field alamat/ongkir bisa tidak
  terjangkau saat keyboard muncul.
- `home_screen`: pesan "Gagal memuat sesi: $error" membocorkan
  `toString()` exception; sekarang `userFacingError`.
- `admin_users_tab` & `admin_promos_tab`: form error memakai `'$e'`;
  sekarang `userFacingError(e)`.
- `location_provider`: pesan "Gagal mengambil lokasi: $e" diganti pesan
  ramah + detail hanya ke log.
- `admin_routes`: pesan `invalid_status` tidak lagi menyebut daftar status
  yang salah ("pending, completed, cancelled"); kini dibangkitkan dari
  `OrderStatus.values` (termasuk `preparing`, `ready`).

## Verifikasi

- `dart analyze` bersih
- `dart test` **225 lulus** (1 tes CORS baru)
- `flutter analyze` bersih
- `flutter test` **114 lulus**
- Manual: preflight `OPTIONS /merchants/me` mengembalikan
  `access-control-allow-methods: GET, POST, PUT, PATCH, DELETE, OPTIONS`
