# P15 — Perbaikan Temuan Uji Coba Demo

Lima temuan dari uji coba demo, semuanya di sisi aplikasi + satu validasi server.

## 1. Voucher ala GoFood

Sebelumnya promo tampil sebagai daftar radio di halaman checkout. Sekarang:

- Checkout hanya punya **satu baris** "Pakai voucher" (atau judul voucher yang
  sedang dipakai + tombol "Ubah").
- Menekannya membuka halaman **Pilih Voucher** (`lib/screens/voucher_screen.dart`).
- Voucher yang tidak memenuhi syarat tampil **abu-abu gelap, tidak bisa
  ditekan**, dengan alasan dari server (`promo.reason`) sebagai keterangan.
- Pilihan "Tanpa voucher" selalu tersedia di paling atas.

Tidak ada perubahan skema: server sudah mengirim `promos[]` lengkap dengan
`eligible`, `discount`, dan `reason` di `POST /orders/estimate`. Klien tetap
hanya mengirim `promoId`; potongan dihitung server.

Tab admin "Promo" diganti nama menjadi "Voucher" agar istilahnya konsisten.
Seed membuat dua voucher contoh: "Diskon 20%" (bisa dipakai) dan "Gratis
ongkir" (khusus pesanan antar, jadi tampil terkunci saat checkout pickup).

## 2. Teks termutilasi (mojibake)

Beberapa berkas tersimpan sebagai UTF-8 yang isinya sudah rusak (UTF-8 dibaca
sebagai CP1252 lalu disimpan ulang). Yang diperbaiki:

- `1Ã— Mie Goreng` → `1× Mie Goreng`
- `Tanpa ongkir â€¢ Jl. ...` → opsi pickup kini **hanya menampilkan alamat
  toko**; label "Tanpa ongkir" dihapus karena ongkir memang tidak berlaku
  untuk pickup.
- Emoji dan tanda `≤` / `×` di tab voucher admin.
- Komentar berkas test yang rusak.

Seluruh karakter rusak sudah dibersihkan dari `lib/`, `test/`, dan `backend/`.

## 3. Teks bernada "masih prototype"

Dihapus atau ditulis ulang:

| Sebelum | Sesudah |
| --- | --- |
| "Semua pesanan akun ini, langsung dari server" (Riwayat) | "Pesanan yang sudah selesai atau dibatalkan" |
| "Mode demo: QRIS ini dibuat aplikasi, bukan dari bank..." | "Pembayaran QRIS di aplikasi ini masih berupa simulasi..." |
| "Pembayaran berhasil (simulasi QRIS)" | "Pembayaran berhasil" |
| "Server: http://..." di layar login | dihapus; info akun demo hanya tampil di mode masuk |
| "Dibangun dengan Flutter (Dart) dan backend Dart sendiri..." (Tentang) | deskripsi manfaat aplikasi |
| "Pastikan backend berjalan" (pesan jaringan) | "Periksa koneksi internet lalu coba lagi" |

Selain itu, beralih ke mode daftar kini **mengosongkan** email/password
pintasan akun demo — sebelumnya pendaftaran langsung ditolak `409 email sudah
terdaftar` karena field terisi kredensial demo.

## 4. Email & nomor telepon wajib saat daftar

- Klien: `Validators.requiredPhone` (baru), label "Nomor Telepon (opsional)"
  → "Nomor Telepon".
- Server: `POST /auth/register` menolak `422 invalid_phone` bila `phone`
  kosong/blank/bukan teks. Akun lama tetap boleh kosong (migrasi v4 tidak
  menyentuh data lama); `PATCH /auth/me` masih boleh mengosongkan nomor.

## 5. Bug lain yang ikut diperbaiki

- `checkout_screen`: pesan gagal pesanan memakai `userFacingError`, bukan
  `toString()` yang bisa membocorkan detail internal.
- `merchant_dashboard_screen`: pesan error kartu & form ongkir memakai
  `userFacingError` (3 + 1 tempat).
- `promo_engine.dart`: komentar `///` yang menempel dan menghasilkan
  dokumentasi rusak.
- `seed.dart`: voucher contoh diletakkan sebelum cek makanan, jadi database
  lama pun mendapat voucher tanpa harus dihapus.

## Verifikasi

- `flutter analyze` bersih
- `flutter test` **114 lulus** (termasuk `test/voucher_screen_test.dart` baru)
- `dart analyze` bersih (lib + tool)
- `dart test` **224 lulus**
- `flutter build web --release` OK

## Skema database

Tidak ada perubahan. `schemaVersion` tetap 5.
