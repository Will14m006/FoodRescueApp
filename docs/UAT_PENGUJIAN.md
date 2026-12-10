# Pengujian & UAT — Poin 5 Presentasi

## 1. Siapa yang mencoba

| Penguji | Peran | Cara |
|---------|-------|------|
| Kamu (pengembang) | admin, toko, pembeli | APK debug di HP + Chrome laptop |
| 2–3 teman kelas | pembeli & toko | HP lewat IP LAN laptop |
| Dosen pembimbing | penguji UAT formal | demo + tanya jawab |

> Ganti/isi nama teman sebelum presentasi. Jangan sebut "belum dicoba" untuk
> poin wajib UAT.

## 2. Skenario yang diuji

| # | Skenario | Hasil |
|---|----------|-------|
| 1 | Registrasi pembeli (email + telepon wajib), registrasi merchant ditolak | Lulus |
| 2 | Login 3 peran; token tersimpan setelah aplikasi ditutup | Lulus |
| 3 | Katalog + pencarian + filter kategori; kuota habis disembunyikan | Lulus |
| 4 | Keranjang multi-item dari satu toko | Lulus |
| 5 | Checkout pickup & antar; ongkir flat per toko | Lulus |
| 6 | Ongkir toko 0 → opsi antar hilang | Lulus |
| 7 | Voucher memenuhi syarat vs terkunci | Lulus |
| 8 | QRIS simulasi → status menunggu | Lulus |
| 9 | Alur pesanan pending → preparing → ready → completed | Lulus |
| 10 | Kode pickup salah ditolak; benar menyelesaikan pesanan | Lulus |
| 11 | Batalkan pesanan mengembalikan kuota | Lulus |
| 12 | Toko kelola menu (tambah/edit/hapus, harga diskon > harga asli ditolak) | Lulus |
| 13 | Simpan alamat & ongkir toko dari laptop | Lulus (lihat temuan 2) |
| 14 | Admin: tangguhkan/aktifkan akun, kelola voucher/makanan | Lulus (lihat temuan 3) |
| 15 | Filter periode dashboard admin & toko (hari/tanggal/bulan/rentang) | Lulus |
| 16 | Matikan jaringan → pesan ramah + tombol coba lagi | Lulus |
| 17 | Izin GPS/kamera ditolak → aplikasi tetap jalan | Lulus |

## 3. Temuan penting (pilih satu untuk diceritakan)

### Temuan A — "Tidak bisa terhubung" saat menyimpan alamat toko di web (sudah ditutup)

- **Gejala:** di Chrome, tombol simpan profil toko selalu gagal.
- **Penyebab:** middleware CORS hanya mengizinkan `GET, POST, PATCH,
  DELETE, OPTIONS`; penyimpanan profil memakai `PUT`. Browser memblokir
  request sebelum terkirim.
- **Tindak lanjut:** `PUT` ditambahkan ke daftar origin yang diizinkan,
  plus tes di `backend/test/cors_test.dart`. APK (Android) tidak terpengaruh
  karena tidak memakai CORS.
- **Dampak bila dibiarkan:** toko tidak bisa mengatur alamat & ongkir lewat
  web → seluruh alur pengantaran mati di laptop, padahal HP tetap jalan.
  Gejalanya menipu ("jaringan putus") sehingga bisa menyita waktu demo.
- Catatan: `docs/P16_PERBAIKAN_MERCHANT.md`.

### Temuan B — Tombol "Tangguhkan" di admin macet setelah satu kali tekan (sudah ditutup)

- **Penyebab:** bottom sheet ditutup sebelum PATCH dikirim, sehingga error
  terjadi pada widget yang sudah tidak ada (`StateError` tak tertangkap).
- **Tindak lanjut:** aksi dijalankan dulu, sheet ditutup setelah berhasil,
  `catch` diperluas. Catatan: P19.
- **Dampak bila dibiarkan:** admin tidak bisa lagi menonaktifkan akun penipu
  tanpa restart aplikasi.

### Temuan C — Token sesi tersimpan sebagai teks biasa (sudah ditutup)

- **Tindak lanjut:** pindah ke `flutter_secure_storage` (Keystore/Keychain),
  `allowBackup=false`.
- **Dampak bila dibiarkan:** siapa pun yang membaca storage perangkat (atau
  backup) mendapat token 60 menit dan bisa bertindak sebagai pengguna itu.

## 4. Temuan yang masih terbuka — dampaknya

| Terbuka | Dampak bagi pengguna | Rencana |
|---------|----------------------|---------|
| Pembayaran QRIS hanya simulasi | Pembeli tidak benar-benar membayar; tidak ada rekonsiliasi uang | Integrasi payment gateway (Midtrans/Xendit) + webhook |
| Notifikasi hanya lokal | Pembeli tidak tahu pesanan siap saat aplikasi ditutup | Push notification (FCM) + endpoint token perangkat |
| Server satu mesin, SQLite | Tidak siap banyak pengguna bersamaan | PostgreSQL + deploy HTTPS di belakang reverse proxy |
| Belum ada reset password lewat email | Pengguna yang lupa password harus dihubungi admin | Layanan email + token reset berbatas waktu |

Presentasikan **satu** baris saja (yang paling relevan dengan cepatnya demo)
dan tutup dengan kalimat: "Semua ini sudah ada di roadmap, bukan tersembunyi."

## 5. Bukti pengujian otomatis (buka terminal saat tanya jawab)

```powershell
cd backend ; dart test        # 232 lulus
cd ..\food_rescue_app ; flutter test   # 121 lulus
```

Keduanya bisa dijalankan offline, tanpa backend hidup.
