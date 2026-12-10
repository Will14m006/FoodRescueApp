# P20 — Filter Pendapatan & Pesanan per Periode

Dashboard admin dan dashboard toko kini bisa memilih periode: **Hari ini**,
**7 hari**, **Bulan ini**, **Bulan lalu**, **rentang tanggal bebas**, atau
**Semua**. Angka pesanan, porsi, dan pendapatan mengikuti periode; angka stok
dan jumlah akun tetap kondisi sekarang.

## Server

`backend/lib/middleware/date_range.dart` (baru):

- `readDateRange(request)` membaca `?from=<ISO-8601>&to=<ISO-8601>` dari query.
  Keduanya inklusif. Nilai tidak valid → `422 invalid_from`/`invalid_to`;
  `from > to` → `422 invalid_range`.
- `rangeScope(range, column)` membuat ekspresi WHERE siap pakai.

Diterapkan di:

| Endpoint | Yang tersaring |
| --- | --- |
| `GET /admin/stats` | pesanan, pendapatan, porsi terselamatkan |
| `GET /admin/orders` | daftar pesanan |
| `GET /merchants/me/stats` | pesanan, pendapatan, porsi terjual |

Akun, toko, dan makanan **tidak** tersaring karena bukan data bertanggal.
Respons menambahkan `range: {from, to}` supaya klien tahu periode yang dipakai.

Klien mengirim instan UTC (`DateTime.toUtc().toIso8601String()`), jadi batas
hari tidak bergeser oleh zona waktu perangkat.

## Klien

- `lib/providers/date_range_provider.dart`: `DatePeriod`, `DateRangeSelection`
  (perhitungan awal/akhir hari, bulan, dan 7 hari), serta
  `adminRangeProvider` & `merchantRangeProvider`.
- `lib/widgets/date_range_bar.dart`: satu baris chip periode + keterangan
  rentang. "Pilih tanggal" membuka `showDateRangePicker`.
- Dipasang di `admin_dashboard_screen.dart` (di atas kartu statistik) dan
  `merchant_dashboard_screen.dart` (di dalam daftar, sebelum statistik).
- `AdminRepository.stats/orders` dan `MerchantRepository.stats` menerima
  `from`/`to`; provider ikut `watch` filter sehingga ganti periode = satu
  request baru.

## Verifikasi

- `dart analyze` bersih
- `dart test` **232 lulus** (6 tes baru di `test/date_filter_test.dart`)
- `flutter analyze` bersih
- `flutter test` **121 lulus** (6 tes baru di `test/date_range_test.dart`)
- Manual: `GET /admin/stats?from=<hari ini>` → 3 pesanan, `Rp 26.000`;
  tanpa filter → 17 pesanan, `Rp 99.000`.
