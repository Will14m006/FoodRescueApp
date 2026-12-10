import 'package:drift/drift.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../auth/jwt_service.dart';
import '../auth/password_hasher.dart';
import '../db/database.dart';
import '../middleware/api_response.dart';
import '../middleware/date_range.dart';
import '../middleware/pagination.dart';
import 'auth_routes.dart' show isValidEmail, normalizeEmail, normalizePhone;
import 'mappers.dart';
import 'order_routes.dart';

/// Endpoint khusus admin.
///
/// Admin **tidak** bisa dibuat lewat HTTP (lihat `auth_routes.dart`) dan tidak
/// bisa menaikkan peran dirinya sendiri lewat API: pembuatan/promosi admin
/// hanya lewat `tool/seed.dart` yang dijalankan di mesin server.
Router adminRoutes({
  required AppDatabase db,
  required JwtService jwt,
  required PasswordHasher hasher,
}) {
  final router = Router();
  final adminOnly = authGuard(jwt, roles: {UserRole.admin});

  /// Buat akun merchant sekaligus profil tokonya dalam satu transaksi.
  ///
  /// Tanpa ini, alur "merchant baru" butuh tiga langkah manual (register →
  /// login → PUT /merchants/me) dan bisa berhenti di tengah: user ber-role
  /// merchant tanpa toko tidak bisa membuat makanan dan membingungkan admin.
  /// Kalau salah satu insert gagal, keduanya dibatalkan.
  router.post(
    '/admin/merchants',
    adminOnly((Request request) async {
      final body = await readJsonObject(request);

      final email = normalizeEmail(
        requireString(body, 'email', maxLength: 254),
      );
      if (!isValidEmail(email)) {
        throw const ApiException(
          422,
          'Format email tidak valid.',
          code: 'invalid_email',
        );
      }
      final password = requireString(body, 'password');
      if (!PasswordHasher.isLengthValid(password)) {
        throw ApiException(
          422,
          'Password harus ${PasswordHasher.minLength}–'
          '${PasswordHasher.maxLengthBytes} byte.',
          code: 'invalid_password',
        );
      }
      final name = requireString(body, 'name', maxLength: 120);
      final phone = normalizePhone(body['phone']);
      final storeName = requireString(body, 'storeName', maxLength: 160);

      final existing = await (db.select(
        db.users,
      )..where((t) => t.email.equals(email))).getSingleOrNull();
      if (existing != null) {
        throw const ApiException(
          409,
          'Email sudah terdaftar.',
          code: 'email_taken',
        );
      }

      // Hash di luar transaksi: bcrypt ~300 ms, jangan tahan lock SQLite.
      final passwordHash = hasher.hash(password);

      final result = await db.transaction(() async {
        final user = await db
            .into(db.users)
            .insertReturning(
              UsersCompanion.insert(
                email: email,
                passwordHash: passwordHash,
                name: name,
                phone: Value(phone),
                role: UserRole.merchant,
              ),
            );
        final merchant = await db
            .into(db.merchants)
            .insertReturning(
              MerchantsCompanion.insert(storeName: storeName, ownerId: user.id),
            );
        return (user, merchant);
      });

      return ApiResponse.created({
        'user': userJson(result.$1),
        'merchant': merchantJson(result.$2),
      });
    }),
  );

  /// Daftar user tanpa `passwordHash`, dengan paginasi.
  ///
  /// `?role=merchant` memfilter; nilai role tak dikenal → 422 agar salah ketik
  /// tidak menghasilkan daftar kosong yang membingungkan.
  router.get(
    '/admin/users',
    adminOnly((Request request) async {
      final page = readPagination(request);
      final roleParam = request.url.queryParameters['role']?.trim();
      final search = request.url.queryParameters['q']?.trim().toLowerCase();

      UserRole? role;
      if (roleParam != null && roleParam.isNotEmpty) {
        role = _roleFromName(roleParam);
        if (role == null) {
          throw const ApiException(
            422,
            'Parameter "role" harus buyer, merchant, atau admin.',
            code: 'invalid_role',
          );
        }
      }

      final statement = db.select(db.users)
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
      if (role != null) {
        statement.where((t) => t.role.equalsValue(role!));
      }
      if (search != null && search.isNotEmpty) {
        statement.where(
          (t) =>
              t.email.lower().contains(search) |
              t.name.lower().contains(search),
        );
      }

      // Total dihitung tanpa LIMIT supaya UI bisa menampilkan "x dari y".
      final all = await statement.get();
      final pageRows = all.skip(page.offset).take(page.limit).toList();

      return ApiResponse.ok({
        'users': pageRows.map(userJson).toList(),
        'count': pageRows.length,
        'total': all.length,
        'limit': page.limit,
        'offset': page.offset,
      });
    }),
  );

  /// Detail satu user + jumlah pesanannya. Dipakai halaman detail admin.
  router.get(
    '/admin/users/<id>',
    adminOnly((Request request) async {
      final user = await _userById(db, request.params['id']);
      if (user == null) {
        throw const ApiException(404, 'Pengguna tidak ditemukan.');
      }

      final orderCount =
          await (db.selectOnly(db.orders)
                ..addColumns([countAll()])
                ..where(db.orders.buyerId.equals(user.id)))
              .getSingle()
              .then((row) => row.read(countAll()) ?? 0);

      final spent =
          await (db.selectOnly(db.orders)
                ..addColumns([db.orders.totalPrice.sum()])
                ..where(db.orders.buyerId.equals(user.id))
                ..where(
                  db.orders.status.equalsValue(OrderStatus.cancelled).not(),
                ))
              .getSingle()
              .then((row) => row.read(db.orders.totalPrice.sum()) ?? 0);

      return ApiResponse.ok({
        'user': userJson(user),
        'stats': {'orders': orderCount, 'spent': spent},
      });
    }),
  );

  /// Tangguhkan / aktifkan akun.
  ///
  /// Hanya `isActive` yang bisa diubah — peran tetap hanya lewat seed CLI,
  /// karena menaikkan peran lewat API berarti siapa pun yang mencuri token
  /// admin bisa mencetak admin baru.
  router.patch(
    '/admin/users/<id>',
    adminOnly((Request request) async {
      final auth = authenticatedUser(request);
      final user = await _userById(db, request.params['id']);
      if (user == null) {
        throw const ApiException(404, 'Pengguna tidak ditemukan.');
      }

      const forbidden = {'role', 'password', 'passwordHash', 'email', 'id'};
      final body = await readJsonObject(request);
      final attempted = forbidden.where(body.containsKey).toList();
      if (attempted.isNotEmpty) {
        throw ApiException(
          422,
          'Field tidak bisa diubah dari sini: ${attempted.join(', ')}.',
          code: 'immutable_field',
        );
      }

      final isActive = body['isActive'];
      if (isActive is! bool) {
        throw const ApiException(
          422,
          'Field "isActive" wajib true/false.',
          code: 'invalid_isActive',
        );
      }

      // Admin tidak boleh mengunci dirinya sendiri: satu-satunya jalan keluar
      // adalah seed CLI di mesin server, yang tidak selalu tersedia saat demo.
      if (user.id == auth.id && !isActive) {
        throw const ApiException(
          409,
          'Kamu tidak bisa menangguhkan akunmu sendiri.',
          code: 'self_suspend',
        );
      }

      final updated = user.copyWith(isActive: isActive);
      await db.update(db.users).replace(updated);

      return ApiResponse.ok({'user': userJson(updated)});
    }),
  );

  /// Semua makanan lintas toko, termasuk yang nonaktif.
  router.get(
    '/admin/foods',
    adminOnly((Request request) async {
      final page = readPagination(request);
      final activeOnly = request.url.queryParameters['active'];

      final statement = db.select(db.surplusFoods)
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
      if (activeOnly == 'true') {
        statement.where((t) => t.isActive.equals(true));
      } else if (activeOnly == 'false') {
        statement.where((t) => t.isActive.equals(false));
      }

      final all = await statement.get();
      final pageRows = all.skip(page.offset).take(page.limit).toList();

      final names = await _merchantNames(db, pageRows.map((f) => f.merchantId));

      return ApiResponse.ok({
        'foods': pageRows
            .map(
              (food) => foodJson(
                food,
                merchantName: names[food.merchantId]?.storeName ??
                    'Mitra Food Rescue',
                merchantAddress: names[food.merchantId]?.address,
                deliveryFee: names[food.merchantId]?.deliveryFee ?? 0,
              ),
            )
            .toList(),
        'count': pageRows.length,
        'total': all.length,
        'limit': page.limit,
        'offset': page.offset,
      });
    }),
  );

  /// Semua pesanan lintas toko, dengan filter status.
  router.get(
    '/admin/orders',
    adminOnly((Request request) async {
      final page = readPagination(request);
      final statusParam = request.url.queryParameters['status']?.trim();

      OrderStatus? status;
      if (statusParam != null && statusParam.isNotEmpty) {
        status = _statusFromName(statusParam);
        if (status == null) {
          throw ApiException(
            422,
            'Parameter "status" harus salah satu: '
            '${OrderStatus.values.map((s) => s.name).join(', ')}.',
            code: 'invalid_status',
          );
        }
      }

      final statement = db.select(db.orders)
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);
      if (status != null) {
        statement.where((t) => t.status.equalsValue(status!));
      }
      final range = readDateRange(request);
      final timeScope = rangeScope(range, db.orders.createdAt);
      if (timeScope != null) statement.where((_) => timeScope);

      final all = await statement.get();
      final pageRows = all.skip(page.offset).take(page.limit).toList();

      final orders = <Map<String, dynamic>>[];
      for (final row in pageRows) {
        orders.add(await orderJsonById(db, row.id));
      }

      return ApiResponse.ok({
        'orders': orders,
        'count': orders.length,
        'total': all.length,
        'limit': page.limit,
        'offset': page.offset,
      });
    }),
  );

  /// Angka ringkas untuk dashboard admin.
  ///
  /// Semua dihitung di SQL (`COUNT`/`SUM`), bukan dengan menarik seluruh tabel
  /// ke memori — tetap murah saat data bertambah.
  ///
  /// `?merchantId=<id>` membatasi makanan & pesanan ke satu toko. Data akun
  /// (`users`) tetap global karena akun bukan milik toko tertentu. Tanpa
  /// parameter = ringkasan seluruh platform.
  router.get(
    '/admin/stats',
    adminOnly((Request request) async {
      final merchantParam = request.url.queryParameters['merchantId']?.trim();
      int? merchantId;
      if (merchantParam != null && merchantParam.isNotEmpty) {
        merchantId = int.tryParse(merchantParam);
        if (merchantId == null) {
          throw const ApiException(
            422,
            'Parameter "merchantId" harus angka.',
            code: 'invalid_merchant',
          );
        }
        final merchant = await (db.select(
          db.merchants,
        )..where((t) => t.id.equals(merchantId!))).getSingleOrNull();
        if (merchant == null) {
          throw const ApiException(404, 'Toko tidak ditemukan.');
        }
      }

      // Filter yang dipakai bersama oleh query makanan & pesanan.
      // Pesanan tidak menyimpan `merchantId`; toko-nya diturunkan dari
      // makanan yang dipesan, jadi penyaringan pesanan lewat subquery id
      // makanan milik toko tersebut.
      final merchantIdChecked = merchantId;
      final foodScope = merchantIdChecked == null
          ? null
          : db.surplusFoods.merchantId.equals(merchantIdChecked);
      final orderScope = merchantIdChecked == null
          ? null
          : db.orders.foodId.isInQuery(
              db.selectOnly(db.surplusFoods)
                ..addColumns([db.surplusFoods.id])
                ..where(db.surplusFoods.merchantId.equals(merchantIdChecked)),
            );
      final totalUsers = await _count(db, db.users);
      final buyers = await _count(
        db,
        db.users,
        where: db.users.role.equalsValue(UserRole.buyer),
      );
      final merchants = await _count(
        db,
        db.users,
        where: db.users.role.equalsValue(UserRole.merchant),
      );
      final admins = await _count(
        db,
        db.users,
        where: db.users.role.equalsValue(UserRole.admin),
      );
      final suspended = await _count(
        db,
        db.users,
        where: db.users.isActive.equals(false),
      );

      final stores = await _count(db, db.merchants);
      final activeFoods = await _count(
        db,
        db.surplusFoods,
        where: foodScope == null
            ? db.surplusFoods.isActive.equals(true)
            : foodScope & db.surplusFoods.isActive.equals(true),
      );
      final remainingQuota = await _sum(
        db,
        db.surplusFoods.quota,
        table: db.surplusFoods,
        where: foodScope == null
            ? db.surplusFoods.isActive.equals(true)
            : foodScope & db.surplusFoods.isActive.equals(true),
      );

      Expression<bool> scoped(Expression<bool> condition) =>
          orderScope == null ? condition : orderScope & condition;

      // Rentang tanggal hanya berlaku untuk pesanan: angka pendapatan/pesanan
      // mengikuti periode yang dipilih. Jumlah akun, toko, dan makanan tetap
      // total karena itu bukan data bertanggal.
      final range = readDateRange(request);
      final timeScope = rangeScope(range, db.orders.createdAt);

      Expression<bool> ranged(Expression<bool>? condition) {
        if (condition == null) return timeScope ?? const Constant(true);
        return timeScope == null ? condition : timeScope & condition;
      }

      Expression<bool> orderWhere(Expression<bool> condition) =>
          ranged(scoped(condition));

      final totalOrders = await _count(db, db.orders, where: orderWhere(
        const Constant(true),
      ));
      // "pending" di dashboard = semua yang belum selesai/batal.
      final pendingOrders = await _count(
        db,
        db.orders,
        where: orderWhere(
          db.orders.status.equalsValue(OrderStatus.pending) |
              db.orders.status.equalsValue(OrderStatus.preparing) |
              db.orders.status.equalsValue(OrderStatus.ready),
        ),
      );
      final completedOrders = await _count(
        db,
        db.orders,
        where: orderWhere(
          db.orders.status.equalsValue(OrderStatus.completed),
        ),
      );
      final cancelledOrders = await _count(
        db,
        db.orders,
        where: orderWhere(
          db.orders.status.equalsValue(OrderStatus.cancelled),
        ),
      );

      // Pesanan batal tidak dihitung sebagai pendapatan.
      final revenue = await _sum(
        db,
        db.orders.totalPrice,
        table: db.orders,
        where: orderWhere(
          db.orders.status.equalsValue(OrderStatus.cancelled).not(),
        ),
      );

      // Berapa porsi yang benar-benar terselamatkan (bukan dibatalkan).
      final portionsQuery = db.selectOnly(db.orders)
        ..addColumns([db.orders.quantity.sum()])
        ..where(
          orderWhere(db.orders.status.equalsValue(OrderStatus.cancelled).not()),
        );
      final portionsSaved = await portionsQuery.getSingle().then(
        (row) => row.read(db.orders.quantity.sum()) ?? 0,
      );

      return ApiResponse.ok({
        'users': {
          'total': totalUsers,
          'buyer': buyers,
          'merchant': merchants,
          'admin': admins,
          'suspended': suspended,
        },
        'merchants': {'total': stores, 'scope': merchantIdChecked},
        'foods': {'active': activeFoods, 'remainingQuota': remainingQuota},
        'orders': {
          'total': totalOrders,
          'pending': pendingOrders,
          'completed': completedOrders,
          'cancelled': cancelledOrders,
          'revenue': revenue,
          'portionsSaved': portionsSaved,
        },
        // Diteruskan apa adanya supaya klien bisa menampilkan periode aktif
        // tanpa menebak zona waktu perangkat.
        'range': {
          'from': range.from?.toIso8601String(),
          'to': range.to?.toIso8601String(),
        },
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
      });
    }),
  );

  /// Ubah alamat toko dari sisi admin. Merchant bisa ubah sendiri lewat
  /// `PUT /merchants/me`; endpoint ini untuk admin yang merapikan data.
  router.patch(
    '/admin/merchants/<id>',
    adminOnly((Request request) async {
      final id = int.tryParse(request.params['id'] ?? '');
      final merchant = id == null
          ? null
          : await (db.select(
              db.merchants,
            )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (merchant == null) {
        throw const ApiException(404, 'Toko tidak ditemukan.');
      }

      final body = await readJsonObject(request);
      final updated = merchant.copyWith(
        storeName:
            _optionalString(body, 'storeName', maxLength: 160) ??
                merchant.storeName,
        address: body.containsKey('address')
            ? Value(_optionalString(body, 'address', maxLength: 400))
            : const Value.absent(),
        deliveryFee: body.containsKey('deliveryFee')
            ? _optionalInt(body, 'deliveryFee', min: 0, max: 1000000)
            : null,
      );
      await db.update(db.merchants).replace(updated);

      return ApiResponse.ok({'merchant': merchantJson(updated)});
    }),
  );

  /// Daftar semua promo, termasuk yang nonaktif — admin yang mengelola.
  router.get(
    '/admin/promos',
    adminOnly((Request request) async {
      final rows = await (db.select(db.promos)
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
          .get();
      return ApiResponse.ok({
        'promos': rows.map(promoJson).toList(),
        'count': rows.length,
      });
    }),
  );

  router.post(
    '/admin/promos',
    adminOnly((Request request) async {
      final body = await readJsonObject(request);
      final input = _PromoInput.parse(body);

      final promo = await db.into(db.promos).insertReturning(
            PromosCompanion.insert(
              title: input.title,
              description: Value(input.description),
              type: Value(input.type),
              value: input.value,
              maxDiscount: Value(input.maxDiscount),
              minSpend: Value(input.minSpend),
              appliesTo: Value(input.appliesTo),
              isActive: Value(input.isActive),
              validFrom: Value(input.validFrom),
              validUntil: Value(input.validUntil),
              firstOrderOnly: Value(input.firstOrderOnly),
              newAccountDays: Value(input.newAccountDays),
              maxUsesPerUser: Value(input.maxUsesPerUser),
            ),
          );

      return ApiResponse.created({'promo': promoJson(promo)});
    }),
  );

  /// Ubah promo. Mengirim `isActive: false` = mematikan promo tanpa
  /// menghapusnya, sehingga pesanan lama yang memakainya tetap punya jejak.
  router.patch(
    '/admin/promos/<id>',
    adminOnly((Request request) async {
      final id = int.tryParse(request.params['id'] ?? '');
      final promo = id == null
          ? null
          : await (db.select(
              db.promos,
            )..where((t) => t.id.equals(id))).getSingleOrNull();
      if (promo == null) {
        throw const ApiException(404, 'Promo tidak ditemukan.');
      }

      final body = await readJsonObject(request);
      final updated = promo.copyWith(
        title: _optionalString(body, 'title', maxLength: 120) ?? promo.title,
        description: body.containsKey('description')
            ? (_optionalString(body, 'description', maxLength: 500) ?? '')
            : promo.description,
        type: body.containsKey('type')
            ? _promoType(body, requireString(body, 'type'))
            : promo.type,
        value: _optionalInt(body, 'value', min: 1, max: 100000000) ??
            promo.value,
        maxDiscount: _optionalInt(body, 'maxDiscount', min: 0, max: 100000000) ??
            promo.maxDiscount,
        minSpend: _optionalInt(body, 'minSpend', min: 0, max: 100000000) ??
            promo.minSpend,
        appliesTo: body.containsKey('appliesTo')
            ? _appliesTo(requireString(body, 'appliesTo'))
            : promo.appliesTo,
        isActive: _optionalBool(body, 'isActive') ?? promo.isActive,
        validFrom: body.containsKey('validFrom')
            ? Value(_optionalDate(body, 'validFrom'))
            : const Value.absent(),
        validUntil: body.containsKey('validUntil')
            ? Value(_optionalDate(body, 'validUntil'))
            : const Value.absent(),
        firstOrderOnly:
            _optionalBool(body, 'firstOrderOnly') ?? promo.firstOrderOnly,
        newAccountDays:
            _optionalInt(body, 'newAccountDays', min: 0, max: 3650) ??
                promo.newAccountDays,
        maxUsesPerUser:
            _optionalInt(body, 'maxUsesPerUser', min: 0, max: 1000) ??
                promo.maxUsesPerUser,
      );
      await db.update(db.promos).replace(updated);

      return ApiResponse.ok({'promo': promoJson(updated)});
    }),
  );

  return router;
}

/// Input promo yang sudah tervalidasi. Aturan bisnis disimpan sebagai angka
/// supaya server bisa menilai tanpa membaca teks bebas.
class _PromoInput {
  const _PromoInput({
    required this.title,
    required this.description,
    required this.type,
    required this.value,
    required this.maxDiscount,
    required this.minSpend,
    required this.appliesTo,
    required this.isActive,
    required this.validFrom,
    required this.validUntil,
    required this.firstOrderOnly,
    required this.newAccountDays,
    required this.maxUsesPerUser,
  });

  final String title;
  final String description;
  final String type;
  final int value;
  final int maxDiscount;
  final int minSpend;
  final String appliesTo;
  final bool isActive;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final bool firstOrderOnly;
  final int newAccountDays;
  final int maxUsesPerUser;

  factory _PromoInput.parse(Map<String, dynamic> body) {
    final type = _promoType(body, requireString(body, 'type'));
    final value = requireInt(body, 'value', min: 1, max: 100000000);
    if (type == 'percent' && value > 100) {
      throw const ApiException(
        422,
        'Promo persen maksimal 100.',
        code: 'invalid_value',
      );
    }

    final from = _optionalDate(body, 'validFrom');
    final until = _optionalDate(body, 'validUntil');
    if (from != null && until != null && until.isBefore(from)) {
      throw const ApiException(
        422,
        'Masa berlaku promo tidak masuk akal.',
        code: 'invalid_validity',
      );
    }

    final description =
        (body['description'] is String ? body['description'] as String : '')
            .trim();
    if (description.length > 500) {
      throw const ApiException(
        422,
        'Field "description" maksimal 500 karakter.',
        code: 'invalid_description',
      );
    }

    return _PromoInput(
      title: requireString(body, 'title', maxLength: 120),
      description: description,
      type: type,
      value: value,
      maxDiscount: _optionalInt(body, 'maxDiscount', min: 0, max: 100000000) ?? 0,
      minSpend: _optionalInt(body, 'minSpend', min: 0, max: 100000000) ?? 0,
      appliesTo: _appliesTo(
        body['appliesTo'] is String ? body['appliesTo'] as String : 'none',
      ),
      isActive: _optionalBool(body, 'isActive') ?? true,
      validFrom: from,
      validUntil: until,
      firstOrderOnly: _optionalBool(body, 'firstOrderOnly') ?? false,
      newAccountDays:
          _optionalInt(body, 'newAccountDays', min: 0, max: 3650) ?? 0,
      maxUsesPerUser:
          _optionalInt(body, 'maxUsesPerUser', min: 0, max: 1000) ?? 0,
    );
  }
}

String _promoType(Map<String, dynamic> body, String raw) {
  const allowed = {'percent', 'nominal', 'freeDelivery'};
  if (!allowed.contains(raw)) {
    throw const ApiException(
      422,
      'Field "type" harus percent, nominal, atau freeDelivery.',
      code: 'invalid_type',
    );
  }
  return raw;
}

String _appliesTo(String raw) {
  const allowed = {'none', 'delivery', 'pickup'};
  if (!allowed.contains(raw)) {
    throw const ApiException(
      422,
      'Field "appliesTo" harus none, delivery, atau pickup.',
      code: 'invalid_appliesTo',
    );
  }
  return raw;
}

DateTime? _optionalDate(Map<String, dynamic> body, String key) {
  final raw = body[key];
  if (raw == null) return null;
  if (raw is! String) {
    throw ApiException(
      422,
      'Field "$key" harus tanggal ISO-8601.',
      code: 'invalid_$key',
    );
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    throw ApiException(
      422,
      'Field "$key" harus tanggal ISO-8601.',
      code: 'invalid_$key',
    );
  }
  return parsed.toUtc();
}

String? _optionalString(
  Map<String, dynamic> body,
  String key, {
  required int maxLength,
}) {
  if (!body.containsKey(key)) return null;
  return requireString(body, key, maxLength: maxLength);
}

int? _optionalInt(
  Map<String, dynamic> body,
  String key, {
  required int min,
  required int max,
}) {
  if (!body.containsKey(key)) return null;
  return requireInt(body, key, min: min, max: max);
}

bool? _optionalBool(Map<String, dynamic> body, String key) {
  if (!body.containsKey(key)) return null;
  final value = body[key];
  if (value is! bool) {
    throw ApiException(
      422,
      'Field "$key" harus true/false.',
      code: 'invalid_$key',
    );
  }
  return value;
}

Future<User?> _userById(AppDatabase db, String? rawId) {
  final id = int.tryParse(rawId ?? '');
  if (id == null) return Future.value(null);
  return (db.select(db.users)..where((t) => t.id.equals(id))).getSingleOrNull();
}

Future<Map<int, Merchant>> _merchantNames(
  AppDatabase db,
  Iterable<int> ids,
) async {
  final unique = ids.toSet().toList();
  if (unique.isEmpty) return const {};
  final rows = await (db.select(
    db.merchants,
  )..where((t) => t.id.isIn(unique))).get();
  return {for (final row in rows) row.id: row};
}

UserRole? _roleFromName(String name) {
  final lower = name.trim().toLowerCase();
  for (final role in UserRole.values) {
    if (role.name == lower) return role;
  }
  return null;
}

OrderStatus? _statusFromName(String name) {
  final lower = name.trim().toLowerCase();
  for (final status in OrderStatus.values) {
    if (status.name == lower) return status;
  }
  return null;
}

Future<int> _count(
  AppDatabase db,
  TableInfo table, {
  Expression<bool>? where,
}) async {
  final expression = countAll();
  final query = db.selectOnly(table)..addColumns([expression]);
  if (where != null) query.where(where);
  final row = await query.getSingle();
  return row.read(expression) ?? 0;
}

Future<int> _sum(
  AppDatabase db,
  Expression<int> column, {
  Expression<bool>? where,
  required TableInfo table,
}) async {
  final expression = column.sum();
  final query = db.selectOnly(table)..addColumns([expression]);
  if (where != null) query.where(where);
  final row = await query.getSingle();
  return row.read(expression) ?? 0;
}
