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
enum OrderStatus { pending, completed, cancelled }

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
}

class Merchants extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get storeName => text().withLength(min: 1, max: 160)();
  IntColumn get ownerId => integer().references(Users, #id)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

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
  IntColumn get totalPrice => integer()();
  TextColumn get pickupCode => text().unique()();
  TextColumn get status =>
      textEnum<OrderStatus>().withDefault(const Constant('pending'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(tables: [Users, Merchants, SurplusFoods, Orders])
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
  int get schemaVersion => 4;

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
    },
    beforeOpen: (details) async {
      // Diulang di sini karena koneksi hasil createInBackground bisa
      // membuat handle baru; memastikan FK tetap menyala.
      await customStatement('PRAGMA foreign_keys = ON;');
    },
  );
}
