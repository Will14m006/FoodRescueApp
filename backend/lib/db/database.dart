import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../config.dart';

part 'database.g.dart';

/// Peran user. Disimpan sebagai teks ("buyer"/"merchant"/"admin") supaya
/// migrasi nanti tidak bergantung pada urutan enum.
enum UserRole { buyer, merchant, admin }

/// Status pesanan. Nilai teksnya lowercase (`pending`/`completed`/`cancelled`)
/// karena itu yang sudah dipakai `OrderStatusX.jsonValue` di aplikasi Flutter.
///
/// Aturan transisi (Architecture.md §6.8): hanya `pending` yang boleh berubah,
/// ke `completed` (divalidasi merchant) atau `cancelled`. Tidak ada rollback.
enum OrderStatus { pending, preparing, ready, completed, cancelled }

class Users extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get email => text().withLength(min: 3, max: 254).unique()();
  TextColumn get passwordHash => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get role => textEnum<UserRole>()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// `false` = akun ditangguhkan admin. User tidak bisa login dan sesi
  /// lamanya ditolak saat `/auth/me` dipanggil. Barisnya **tidak** dihapus:
  /// pesanan lama harus tetap menunjuk ke pembeli yang sah.
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  /// Nomor telepon kontak (opsional). Admin tidak wajib mengisi; yang butuh
  /// justru pembeli (dihubungi merchant saat pick-up) dan merchant (dihubungi
  /// pembeli saat barang bermasalah). Disimpan dalam bentuk ternormalisasi
  /// `+62...` supaya tombol "Telepon"/"WhatsApp" bisa dipakai langsung.
  TextColumn get phone => text().withLength(min: 6, max: 20).nullable()();

  /// Alamat default pembeli, dipakai untuk delivery. Null = belum diisi.
  TextColumn get address => text().withLength(min: 1, max: 400).nullable()();
}

class Merchants extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get storeName => text().withLength(min: 1, max: 160)();
  IntColumn get ownerId => integer().references(Users, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Alamat toko. Ditampilkan di halaman checkout supaya pembeli tahu harus
  /// ke mana. Null = belum diisi (toko lama), checkout pickup tetap jalan.
  TextColumn get address => text().withLength(min: 1, max: 400).nullable()();

  /// Tarif ongkir tetap untuk pesanan delivery, dalam rupiah. 0 = toko belum
  /// menyediakan delivery, jadi opsi itu disembunyikan di checkout.
  ///
  /// Tarif tetap, bukan per km: demo harus jalan offline dan tanpa layanan
  /// peta. Upgrade ke tarif berbasis jarak = ganti kolom ini dengan hitungan
  /// di server, tanpa mengubah klien.
  IntColumn get deliveryFee => integer().withDefault(const Constant(0))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {ownerId},
  ];
}

class SurplusFoods extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get merchantId => integer().references(Merchants, #id)();
  TextColumn get name => text().withLength(min: 1, max: 160)();
  TextColumn get description => text().withDefault(const Constant(''))();
  IntColumn get originalPrice => integer()();
  IntColumn get discountPrice => integer()();
  IntColumn get quota => integer()();
  TextColumn get pickupWindow => text()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  /// Nama file foto menu di `data/uploads/`, bukan URL penuh — host bisa
  /// berubah (localhost vs LAN) tanpa merusak data. Null = pakai gambar
  /// bawaan aplikasi sesuai kategori.
  TextColumn get imageFile => text().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Orders extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get buyerId => integer().references(Users, #id)();
  IntColumn get foodId => integer().references(SurplusFoods, #id)();
  IntColumn get quantity => integer()();

  /// Total yang ditagih = subtotal - diskon + ongkir. Rinciannya disimpan
  /// terpisah supaya laporan tidak perlu menghitung ulang dari harga menu
  /// yang bisa berubah.
  IntColumn get totalPrice => integer()();

  /// Harga menu × jumlah, sebelum diskon dan ongkir.
  IntColumn get subtotal => integer().withDefault(const Constant(0))();
  IntColumn get discount => integer().withDefault(const Constant(0))();
  IntColumn get deliveryFee => integer().withDefault(const Constant(0))();

  /// `pickup` = ambil di toko (default), `delivery` = diantar.
  TextColumn get fulfillment =>
      text().withDefault(const Constant('pickup'))();

  /// Alamat tujuan; null untuk pickup.
  TextColumn get deliveryAddress =>
      text().withLength(min: 1, max: 400).nullable()();

  /// Catatan pembeli untuk toko (mis. "tanpa sambal").
  TextColumn get note => text().withLength(min: 1, max: 300).nullable()();

  /// Promo yang dipakai, untuk audit & hitung pemakaian. Null = tanpa promo.
  IntColumn get promoId => integer().nullable()();

  /// `unpaid` atau `paid`. Pesanan pickup tanpa QRIS langsung dianggap
  /// dibayar di tempat, jadi hanya pesanan QRIS yang boleh tertinggal unpaid.
  TextColumn get paymentStatus =>
      text().withDefault(const Constant('unpaid'))();

  TextColumn get pickupCode => text().unique()();
  TextColumn get status =>
      textEnum<OrderStatus>().withDefault(const Constant('pending'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Promo yang dibuat admin. Aturan disimpan sebagai kolom, bukan teks bebas:
/// server yang menilai kelayakan, klien hanya menampilkan hasilnya.
class Promos extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withLength(min: 1, max: 120)();
  TextColumn get description =>
      text().withDefault(const Constant(''))();

  /// `percent`, `nominal`, atau `freeDelivery` (potong ongkir jadi 0).
  TextColumn get type => text().withDefault(const Constant('percent'))();

  /// Persen (1..100) untuk `percent`, rupiah untuk `nominal`.
  IntColumn get value => integer()();

  /// Batas potongan untuk promo persen. 0 = tanpa batas.
  IntColumn get maxDiscount => integer().withDefault(const Constant(0))();
  IntColumn get minSpend => integer().withDefault(const Constant(0))();

  /// `none` | `delivery` | `pickup`. Menentukan opsi mana yang dapat promo.
  TextColumn get appliesTo =>
      text().withDefault(const Constant('none'))();

  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  DateTimeColumn get validFrom => dateTime().nullable()();
  DateTimeColumn get validUntil => dateTime().nullable()();

  /// Hanya untuk akun yang belum pernah menyelesaikan pesanan.
  BoolColumn get firstOrderOnly =>
      boolean().withDefault(const Constant(false))();

  /// Hanya untuk akun yang mendaftar maksimal N hari lalu. 0 = tanpa batas.
  IntColumn get newAccountDays => integer().withDefault(const Constant(0))();

  /// Berapa kali satu akun boleh memakai promo ini. 0 = tanpa batas.
  IntColumn get maxUsesPerUser => integer().withDefault(const Constant(0))();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Satu baris = satu makanan di dalam pesanan. Nama & harga disalin saat
/// checkout supaya riwayat tidak berubah kalau merchant mengedit menu.
///
/// `orders.foodId`/`quantity` tetap diisi (item pertama & total porsi) demi
/// kompatibilitas endpoint lama; sumber kebenaran untuk rincian adalah tabel
/// ini.
class OrderItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get orderId => integer().references(Orders, #id)();
  IntColumn get foodId => integer().references(SurplusFoods, #id)();
  TextColumn get foodName => text().withLength(min: 1, max: 160)();
  IntColumn get quantity => integer()();
  IntColumn get unitPrice => integer()();
  IntColumn get lineTotal => integer()();
}

@DriftDatabase(
  tables: [Users, Merchants, SurplusFoods, Orders, OrderItems, Promos],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Membuka database di file SQLite.
  ///
  /// `setup` dipakai untuk PRAGMA, bukan query: PRAGMA hanya berlaku per
  /// koneksi, jadi harus dipasang saat koneksi dibuat.
  factory AppDatabase.open(AppConfig config) {
    return AppDatabase(
      NativeDatabase.createInBackground(
        File(config.databaseFile),
        setup: (raw) {
          // WAL: baca dan tulis boleh berjalan bersamaan, jauh lebih aman
          // untuk server daripada mode journal default.
          raw.execute('PRAGMA journal_mode = WAL;');
          // SQLite mematikan FK secara default — tanpa ini, references() di
          // atas hanya dekorasi tanpa penegakan.
          raw.execute('PRAGMA foreign_keys = ON;');
          raw.execute('PRAGMA busy_timeout = 5000;');
        },
      ),
    );
  }

  /// Ganti nilai `true` sementara hanya saat debugging query.
  /// Log SQL bisa memuat data pribadi, jadi default-nya diam.
  static bool logStatements = false;

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
    },
    onUpgrade: (m, from, to) async {
      // v2: kolom `isActive` untuk penangguhan akun oleh admin. Baris lama
      // otomatis aktif, jadi tidak ada user yang tiba-tiba terkunci.
      if (from < 2) {
        await m.addColumn(users, users.isActive);
      }
      // v3: foto menu unggahan merchant. Null = gambar bawaan, jadi
      // makanan lama tetap tampil tanpa perlu diisi ulang.
      if (from < 3) {
        await m.addColumn(surplusFoods, surplusFoods.imageFile);
      }
      // v4: nomor telepon opsional. Null = belum diisi, jadi akun lama
      // tidak perlu dilengkapi dan aplikasi tetap berjalan.
      if (from < 4) {
        await m.addColumn(users, users.phone);
      }
      // v5: alamat toko + ongkir tetap, alamat pembeli, rincian pembayaran
      // pesanan, dan tabel promo. Semua kolom baru punya default atau
      // nullable, jadi data lama tetap valid tanpa diisi ulang.
      if (from < 5) {
        await m.addColumn(merchants, merchants.address);
        await m.addColumn(merchants, merchants.deliveryFee);
        await m.addColumn(users, users.address);
        await m.addColumn(orders, orders.subtotal);
        await m.addColumn(orders, orders.discount);
        await m.addColumn(orders, orders.deliveryFee);
        await m.addColumn(orders, orders.fulfillment);
        await m.addColumn(orders, orders.deliveryAddress);
        await m.addColumn(orders, orders.note);
        await m.addColumn(orders, orders.promoId);
        await m.addColumn(orders, orders.paymentStatus);
        await m.createTable(promos);
        // v5 juga: rincian multi-item, karena keranjang bisa berisi >1 makanan
        // dari toko yang sama.
        await m.createTable(orderItems);
      }
    },
    beforeOpen: (details) async {
      // Diulang di sini karena koneksi hasil createInBackground bisa
      // membuat handle baru; memastikan FK tetap menyala.
      await customStatement('PRAGMA foreign_keys = ON;');
    },
  );
}
