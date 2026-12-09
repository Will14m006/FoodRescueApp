# P13: Project Review — Finding Bug, Fixing Bug, Small Feature

> Instruksi: "Permasalahan2 · Project review · Add · Finding Bug · Fixing Bug ·
> Add small features."

P13 adalah **review aplikasi sendiri** (bukan aplikasi rekan seperti P10):
baca ulang alur nyata, temukan cacat yang belum tertangkap test, perbaiki
dengan test regresi, lalu tambah satu fitur kecil yang memang dibutuhkan
alur tersebut.

## Ringkasan hasil

| Item | Hasil |
|---|---|
| Bug ditemukan | **4** (semua valid, semua diperbaiki) |
| Fitur kecil ditambah | **1** (rincian pesanan bisa dibuka) |
| Test baru | 7 di app + 1 di backend |
| Total test | app **99 lulus**, backend **219 lulus** |
| `flutter analyze` / `dart analyze` | bersih |

## 1 — Finding Bug

| # | Bug | Titik kode | Dampak ke pengguna |
|---|---|---|---|
| 1 | Alamat & catatan tidak bisa dikosongkan | `providers/checkout_provider.dart:26` | Pembeli menghapus alamat, tapi alamat lama tetap terkirim. Pesanan **pickup** ikut membawa alamat basi; pesanan delivery bisa dikirim ke alamat yang sudah tidak dipakai. |
| 2 | Keranjang terbawa antar akun | `providers/cart_provider.dart:23` | Logout lalu login akun lain di perangkat yang sama: keranjang pembeli sebelumnya masih ada. Toko, harga, dan porsi orang lain terlihat. |
| 3 | "Bayar nanti" buntu | `screens/order_status_screen.dart:170`, `widgets/qris_sheet.dart:187` | Tombol di sheet QRIS menjanjikan "Bayar nanti di halaman pesanan", tapi halaman pesanan hanya menampilkan pesan "Bayar QRIS saat memesan lewat checkout". Pesanan **tidak bisa dilunasi** setelah checkout ditutup. |
| 4 | Alasan promo menampilkan angka mentah | `backend/lib/promos/promo_engine.dart:56` | "Minimal belanja Rp 50000" — berbeda dari sisa aplikasi yang memakai `Rp 50.000`. Terlihat seperti bug data, bukan format. |

Empat hal lain yang juga ditemukan dan ikut dirapikan:

- "Kosongkan keranjang" menghapus semuanya dalam **satu tap tanpa konfirmasi**
  (`cart_screen.dart`).
- FAQ Pusat Bantuan masih menjelaskan fitur foto bukti yang sudah dihapus.
- Field `Order.proofPhoto` tidak pernah diisi sejak fitur bukti pickup dihapus
  — menganggur di model.
- Kartu pesanan hanya menampilkan makanan pertama; pembeli tidak bisa
  memastikan isi pesanannya.

## 2 — Fixing Bug

### Bug #1 — `copyWith` yang tidak bisa mengosongkan

```dart
// sebelum: null dianggap "jangan diubah"
CheckoutState copyWith({String? address, String? note}) => CheckoutState(
  address: address ?? this.address,
  note: note ?? this.note,
);

// sesudah: nullable memakai penanda _unset, pola yang sudah dipakai promoId
CheckoutState copyWith({
  Fulfillment? fulfillment,
  Object? promoId = _unset,
  Object? address = _unset,
  Object? note = _unset,
}) => CheckoutState(
  address: identical(address, _unset) ? this.address : address as String?,
  note: identical(note, _unset) ? this.note : note as String?,
  ...
);
```

### Bug #2 — keranjang ikut akun

```dart
class CartNotifier extends Notifier<List<CartLine>> {
  @override
  List<CartLine> build() {
    // Bangun ulang saat id akun berubah. Memakai select(id) supaya
    // mengedit profil tidak mengosongkan keranjang.
    ref.watch(currentUserProvider.select((user) => user?.id));
    return const [];
  }
```

`ref.watch` di `build` membuat Riverpod membuang state lama dan memanggil
`build` lagi saat id berubah — tidak perlu `ref.listen` manual atau
membersihkan keranjang di `logout()` (yang akan melewatkan kasus token
kedaluwarsa).

### Bug #3 — bayar dari halaman pesanan

`showQrisSheet` menerima `onPay` opsional, sehingga sheet yang sama dipakai
dua alur:

```dart
// checkout: setelah pesanan dibuat
await showQrisSheet(context, order: order);

// status pesanan: "bayar nanti"
await showQrisSheet(
  context,
  order: order,
  onPay: () => ref.read(ordersProvider.notifier).pay(order.id),
);
```

Tombol pembeli berubah dari "Belum dibayar" (pesan saja) menjadi
**"Bayar QRIS"** yang benar-benar membuka QRIS; setelah lunas berubah jadi
"Sudah dibayar". Server tetap menolak pembayaran ganda (`409 already_paid`).

### Bug #4 — format rupiah di pesan server

Backend tidak mengimpor `Formatters` milik aplikasi, jadi helper kecil
`_rupiah()` ditulis di `promo_engine.dart`. Sekarang:
"Minimal belanja **Rp 50.000** untuk memakai promo ini."

## 3 — Add Small Feature

**Rincian pesanan bisa dibuka.** `lib/widgets/order_detail_sheet.dart`

Kartu pesanan sengaja ringkas ("Roti Sisa • 3 porsi"), jadi pembeli tidak
tahu persis apa yang ia pesan. Bottom sheet baru menampilkan:

- semua item + jumlah + harga per baris,
- subtotal, potongan promo (dengan nama promonya), ongkir, total,
- metode (ambil/antar) + alamat pengantaran,
- catatan untuk toko.

Tidak ada request baru — seluruh data sudah ada di `Order.items`. Kartu
dipakai di tab **Pesanan** dan **Riwayat**; `OrderCard` mendapat parameter
opsional `onTap` sehingga tetap bisa dipakai sebagai kartu read-only.

## 4 — Test regresi

`test/p13_review_test.dart` (7 test):

| Test | Menjaga |
|---|---|
| `alamat bisa dikosongkan kembali` | Bug #1 |
| `catatan bisa dikosongkan kembali` | Bug #1 |
| `tanpa argumen, nilai lama tetap dipakai` | `copyWith` tidak over-reset |
| `promo juga bisa dilepas (null)` | regresi promoId |
| `ganti akun mengosongkan keranjang` | Bug #2 |
| `mengedit profil (id sama) tidak mengosongkan keranjang` | Bug #2 tidak over-reset |
| `pay mengirim id pesanan dan menandai lunas` | Bug #3 (jalur notifier) |

`backend/test/checkout_test.dart` (+1):

| Test | Menjaga |
|---|---|
| `alasan promo memakai rupiah berformat, bukan angka mentah` | Bug #4 |

Catatan proses: dua test keranjang awalnya gagal karena `authProvider` belum
selesai resolve saat `cartProvider` dibaca (id `null` → `1` dianggap ganti
akun). Test diperbaiki dengan `await container.read(authProvider.future)`
lebih dulu — **bukan** dengan melonggarkan perilaku.

## 5 — Bukti verifikasi

```
flutter analyze        -> No issues found!
flutter test           -> 00:12 +99: All tests passed!
dart analyze (backend) -> No issues found!
dart test  (backend)   -> 00:28 +219: All tests passed!
```

## 6 — Yang sengaja tidak dikerjakan

| Hal | Alasan |
|---|---|
| Refactor `_BuyerActions` / `_StaffActions` jadi satu widget | Dua peran punya aksi berbeda; menyatukan hanya menambah parameter bool. |
| Simpan keranjang ke disk | Keranjang basi berisi porsi yang sudah habis lebih berbahaya daripada kehilangan keranjang. |
| Hapus `Order.proofPhoto` dari model | Masih dipakai serialisasi cache lama; menghapus butuh migrasi cache. Dicatat sebagai pengangguran yang aman. |
