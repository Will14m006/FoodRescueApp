# Skenario Demo Presentasi (±12 menit)

Pemetaan skenario → 5 poin wajib:

| Poin | Skenario |
|------|----------|
| 1. Masalah & pengguna | Narasi pembuka (bukan demo) |
| 2. Fitur selesai | Skenario 1–3 (sisi pembeli), 5 (sisi toko), 6 (admin) |
| 3. Arsitektur | `docs/ARSITEKTUR_PENJELASAN.md` + diagram di slide |
| 4. Demo alur utama + 1 kondisi gagal | Skenario 1–4 (gagal di tiap skenario) |
| 5. Pengujian & UAT | `docs/UAT_PENGUJIAN.md` |

Posisi layar: **HP = pembeli**, **Chrome laptop = toko/admin**.
Urutan ini menjaga data tetap konsisten (bikin pesanan → olah di laptop →
selesaikan di HP).

---

## Skenario 1 — Pembeli: katalog → keranjang → voucher (termasuk GAGAL)

1. HP: login `buyer@foodrescue.id` / `DemoFood123`.
   → Dashboard katalog, banner lokasi, chip kategori, card "Nasi Goreng Sisa".
2. Ketik "nasi" di pencarian → daftar menyaring.
3. Ketuk **Pesan** pada Nasi Goreng Sisa (`Rp 9.000`, sisa 2) → isi jumlah 2 →
   **Tambah ke keranjang**. Tambah **Es Teh Manis** juga.
4. Buka keranjang → **Checkout**.
5. Di checkout: pilih **Antar** (ongkir Rp 5.000 dari Warung Bu Siti) →
   **Pakai voucher**.
   → Halaman voucher: **Diskon 20%** bisa dipilih; **Gratis ongkir** ikut
   tersedia karena memilih Antar.
6. **GAGAL (disiapkan)**: ini butuh voucher yang **tidak memenuhi syarat**.
   Voucher `Gratis ongkir` dari seed memakai tipe `freeDelivery`, dan
   checkout mode **Ambil sendiri** — server menandainya tidak layak.
   Jadi: kembali ke **Pakai voucher** dengan mode **Ambil sendiri** aktif →
   - voucher **Gratis ongkir** abu-abu gelap, **tidak bisa ditekan**,
     alasan dari server tercetak di bawahnya.
   - Narasi: *"Aturan promo divalidasi server, bukan UI — server yang
     menentukan layak/tidak, klien hanya menampilkan keputusannya."*
   - (Kalau voucher tidak tampil sama sekali di database demo: admin →
     Voucher → tambah voucher aktif, lalu refresh layar ini.)
7. Pilih **Diskon 20%** → kembali ke checkout, total turun (potongan
   maksimal Rp 10.000).

## Skenario 2 — Pembeli: QRIS simulasi → status pesanan

8. **Bayar** → sheet QRIS (barcode digambar lokal) → **Saya sudah bayar**.
   → Status pesanan `Menunggu konfirmasi`. Pembeli **belum** melihat kode pickup.
9. Pindah ke layar laptop (Skenario 5 dulu), lalu balik ke HP untuk
   Skenario 4.

## Skenario 3 — Validasi form (GAGAL, cepat)

- HP: Profil → **Ubah** → kosongkan **Email** atau isi `bukan-email` → Simpan.
  → Pesan validasi di bawah field, tombol tidak mengirim.
- HP: logout → login salah password → "Email atau password salah." (bukan
  stack trace; pesan dari server).
- Matikan Wi-Fi HP sebentar → tarik refresh katalog →
  "Tidak bisa terhubung ke server." → nyalakan Wi-Fi → **Coba Lagi**.

## Skenario 4 — Pembeli: selesaikan pesanan + GAGAL kode pickup

10. Setelah toko menandai **Siap** (Skenario 5), HP membuka detail pesanan:
    tombol **Konfirmasi diterima** (isi kode dari toko).
11. **GAGAL (disiapkan)**: masukkan kode salah `RESCUE-00000000` →
    server menolak, pesanan tetap `ready`.
12. Masukkan kode yang tampil di layar toko (format `RESCUE-XXXXXXXX`) →
    pesanan `Selesai`, status di riwayat HP berubah.
    Narasi: *"Kode hanya diterbitkan setelah transaksi selesai — mencegah
    pembeli mengklaim pesanan orang lain."*

## Skenario 5 — Toko (laptop): kelola pesanan, menu, filter periode

13. Chrome: login `toko@foodrescue.id` → dashboard **Warung Bu Siti**.
14. Tab **Pesanan**: pesanan baru dari HP tampil paling atas.
    **Terima** → **Siap** (merchant melihat kode pickup untuk dibacakan/diperlihatkan).
15. **Filter periode** (baru, P20): chip **Hari ini / 7 hari / Bulan ini /
    Bulan lalu / Pilih tanggal / Semua** → angka Pesanan, Porsi terjual,
    Pendapatan langsung berubah.
    Contoh angka: **Semua** = 17 pesanan / Rp 99.000, **Hari ini** = 3 / Rp 26.000.
16. Tab **Menu** → **Tambah makanan** → isi form:
    - **GAGAL**: harga diskon lebih besar dari harga asli → error validasi.
    - Benar: nama "Roti Bakar Keju", asli 18.000, diskon 6.000, kuota 2 →
      muncul di katalog HP (refresh).

## Skenario 6 — Admin (laptop): tangguhkan akun (GAGAL jika aturan dilanggar) + filter

17. Chrome tab baru (atau logout) → `admin@foodrescue.id`.
18. Dashboard: filter periode sama seperti toko; filter toko (`Semua toko`).
19. Tab **Pengguna** → cari akun uji → **Tangguhkan** → akun nonaktif, login
    akun itu ditolak server (`403 account_suspended`). **Aktifkan** kembali.
    - **GAGAL (disiapkan)**: tombol **Tangguhkan** pada baris akun **admin
      sendiri** memang tidak muncul / ditolak; kalau dicoba lewat API,
      server menolak `403`. Tombol di baris lain tetap berfungsi (bug P19
      sudah diperbaiki — dulu tombol macet setelah satu percobaan).
20. Tab **Voucher**: daftar voucher global lintas toko.
21. Tab **Pesanan** → semua pesanan lintas toko, filter status + periode.

## Skenario 7 — Keamanan (opsional, 30 detik)

- Di DevTools laptop: Application → Local Storage: **tidak ada token**.
  Token di Flutter Secure Storage (Android Keystore; web memakai secure
  context).
- Backend log menampilkan status 401/403 normal, tanpa stack trace, tanpa
  password/kode pickup.

---

## Checklist sebelum masuk ruang presentasi

- [ ] `dart run bin/server.dart --host 0.0.0.0` jalan; `/health` = ok
- [ ] HP & laptop di Wi-Fi yang sama; IP di APK = IP Wi-Fi laptop hari itu
- [ ] Firewall mengizinkan port 8080 (Private)
- [ ] `flutter run -d chrome --web-port=5000` terbuka
- [ ] Login admin/toko/buyer sudah dicoba sekali (JWT 60 menit — login ulang
      kalau demo panjang)
- [ ] Data cukup: ada makanan dengan kuota > 0 dan satu voucher aktif
- [ ] Tahu dua kondisi gagal yang akan ditunjukkan: **voucher terkunci** dan
      **kode pickup salah**

## Reset cepat di tengah presentasi

- Pesanan kacau → admin (laptop) → **Pesanan** → batalkan.
- Stok habis → toko → **Menu** → ubah kuota.
- Voucher nonaktif → admin → **Voucher** → aktifkan / tambah.
