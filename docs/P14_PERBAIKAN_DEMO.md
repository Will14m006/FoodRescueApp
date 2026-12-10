# P14: Perbaikan Demo — Error Merah, Alamat, Alur Pesanan

Tiga permintaan dari hasil uji coba aplikasi sebelum presentasi.

## 1 — Tulisan merah di layar

**Penyebab.** Error dilempar ke UI apa adanya dengan `'$error'`. Exception apa
pun (mis. `SocketException: Failed host lookup`, plugin GPS tidak terdaftar,
`StateError`) dicetak sebagai teks merah di tengah layar. Isinya detail
internal yang tidak berguna bagi pengguna dan terlihat seperti crash.

**Perbaikan.** `userFacingError()` di `core/network/api_exception.dart`:

```dart
String userFacingError(Object error) {
  if (error is ApiException) return error.message;
  return 'Terjadi kendala. Coba lagi sebentar.';
}
```

Hanya `ApiException` (pesan yang memang ditulis server untuk pengguna) yang
ditampilkan. Semua `AppFeedback.error`, `ErrorStateView`, dan layar yang
sebelumnya memakai `'$error'` sekarang memakai helper ini.

Ikut diperbaiki: banner lokasi tidak lagi merah saat GPS hanya belum aktif —
lokasi bersifat opsional, jadi pesannya netral.

## 2 — Kolom alamat "membal" saat diketik

**Penyebab.** `checkoutEstimateProvider` memakai `ref.watch(checkoutStateProvider)`
— **seluruh** state, termasuk `address` dan `note`. Setiap huruf yang diketik
mengubah state → provider refetch ke server → layar masuk `loading` →
subtree diganti `CircularProgressIndicator` → `TextField` dibangun ulang →
fokus dan posisi kursor hilang. Terasa seperti kolom "membal" tiap ketikan.

**Perbaikan.** Hanya field yang mempengaruhi harga yang dipantau:

```dart
final pricing = ref.watch(
  checkoutStateProvider.select((s) => (s.fulfillment, s.promoId)),
);
final address = ref.read(checkoutStateProvider).address; // saat submit
```

Alamat & catatan tidak mengubah total, jadi tidak memicu refetch. Ganti
pickup↔delivery atau pilih promo **tetap** refetch (diuji).

### GPS menampilkan koordinat, bukan alamat

**Perbaikan.** `ReverseGeocoder` baru memakai Nominatim (OpenStreetMap) lewat
`http` yang sudah menjadi dependensi — tidak menambah paket. `LocationResult`
sekarang membawa `address` dan `displayText`:

- alamat ditemukan → diisi ke kolom alamat;
- layanan alamat gagal → jatuh ke koordinat + pesan agar pembeli menambah
  patokan.

Reverse geocoding **tidak pernah** menggagalkan pemesanan: kegagalan hanya
menghilangkan alamat, bukan posisi.

## 3 — Alur pesanan seperti aplikasi pesan-antar

Status lama: `pending → completed`. Toko yang memverifikasi kode, jadi pembeli
tidak punya peran saat serah-terima.

Status baru:

| Status | Arti | Aksi pembeli | Aksi toko |
|---|---|---|---|
| `pending` | dibuat & dibayar, menunggu toko | Batalkan | **Terima** / Tolak |
| `preparing` | toko menerima, sedang menyiapkan | Batalkan | **Tandai siap** / Batalkan |
| `ready` | siap diambil/diantar | **Konfirmasi terima** (kode) | Tampilkan kode ke pembeli/driver |
| `completed` | pembeli memasukkan kode | — | — |
| `cancelled` | dibatalkan sebelum siap | — | — |

Endpoint baru di backend:

```
POST /orders/<id>/accept   merchant/admin, pending → preparing (wajib sudah dibayar)
POST /orders/<id>/ready    merchant/admin, preparing → ready
POST /orders/<id>/complete buyer, ready → completed (wajib pickupCode)
```

Perubahan aturan:

- `complete` sekarang **hanya untuk pembeli**. Server menolak token merchant
  (`403`), jadi bukti serah-terima benar-benar dipegang pembeli.
- Membatalkan hanya boleh sebelum `ready`; setelah siap, makanan sudah
  dibuat sehingga tidak boleh dibuang begitu saja (`409`).
- Toko tidak bisa menerima pesanan yang belum dibayar (`409 unpaid`).
- `pickupCode` **baru dikirim ke pembeli setelah pesanan selesai**. Toko dan
  admin melihatnya saat `ready` untuk dibacakan. Sebelum itu kode disembunyikan
  supaya konfirmasi tidak menjadi formalitas (pembeli tidak bisa "menebak"
  kode miliknya sendiri).
- `cancel` memakai `from: order.status` sehingga pembatalan dari `preparing`
  juga benar dan kuota kembali sekali saja (satu transaksi).

UI:

- Tab **Pesanan** menampilkan tiga status aktif plus petunjuk satu baris
  ("Menunggu restoran mengonfirmasi…", "Restoran sedang mempersiapkan…",
  "Pesanan siap! Masukkan kode…").
- Dashboard toko punya tombol **Terima pesanan** → **Tandai siap**, lalu
  menampilkan kode untuk dibacakan.
- Pembeli mendapat tombol **Konfirmasi Terima** di status `ready`.
- Filter admin bertambah `preparing` & `ready`; badge dock menghitung semua
  status aktif.

## Verifikasi

```
flutter analyze        -> No issues found!
flutter test           -> 109 lulus
dart analyze (backend) -> No issues found!
dart test  (backend)   -> 223 lulus
```

Test baru:

- `test/p14_flow_test.dart` (8): pesan error ramah, tidak ada refetch saat
  mengetik alamat, refetch saat ganti fulfillment, label status, alur
  `accept → markReady` di notifier.
- `backend/test/order_test.dart`: 9 test alur status (termasuk penolakan
  pesanan belum dibayar, konfirmasi sebelum siap, toko tidak boleh
  mengonfirmasi, kode baru terlihat setelah siap).
- `test/advanced_features_test.dart`: alamat reverse geocoding dipilih lebih
  dulu daripada koordinat.

## Yang sengaja tidak dikerjakan

| Hal | Alasan |
|---|---|
| Estimasi ulang saat alamat berubah | Harga tidak bergantung pada alamat; ongkir flat per toko. Kalau nanti ongkir berbasis jarak, kembalikan `address` ke `watch`. |
| Reverse geocoding berbayar (Google Maps) | Nominatim cukup untuk demo dan tanpa API key. Batasannya (±1 req/detik) jauh di atas kebutuhan satu pengguna. |
| Timer/auto-refresh status pesanan | Demo satu perangkat; tombol refresh sudah ada di dock. |
