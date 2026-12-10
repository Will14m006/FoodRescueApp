import 'package:drift/drift.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_middleware.dart';
import '../auth/jwt_service.dart';
import '../db/database.dart';
import '../middleware/api_response.dart';
import '../middleware/date_range.dart';
import '../orders/pickup_code.dart';
import '../promos/promo_engine.dart';
import 'mappers.dart';
import 'merchant_routes.dart';

/// Pesanan.
///
///   POST  /orders                  buyer, kuota dipotong transaksional
///   GET   /orders                  buyer: miliknya; merchant: tokonya; admin: semua
///   GET   /orders/<id>             pemilik / merchant toko / admin
///   POST  /orders/<id>/accept      merchant toko / admin: terima pesanan (pending -> preparing)
///   POST  /orders/<id>/ready       merchant toko / admin: siap diambil/diantar
///   POST  /orders/<id>/complete    pembeli, wajib kirim pickupCode dari toko
///   POST  /orders/<id>/cancel      pembeli / merchant toko / admin
///   POST  /orders/<id>/pay         pembeli, simulasi QRIS lunas
///   POST  /orders/estimate         publik-checkout: hitung total + promo tanpa memesan
///
/// Alur (seperti aplikasi pesan-antar):
///   pending  -> pesanan dibuat & dibayar, menunggu toko menerima
///   preparing-> toko menerima, sedang menyiapkan
///   ready    -> siap diambil / sedang diantar; pembeli sudah boleh konfirmasi
///   completed-> pembeli memasukkan kode yang diberikan toko/driver
///   cancelled-> dibatalkan sebelum `ready`, kuota dikembalikan
///
/// Aturan (Architecture.md §5): pesanan **tidak pernah** dihapus dan tidak
/// pernah ditimpa. Batal = ubah status + kembalikan kuota, satu transaksi.
Router orderRoutes({required AppDatabase db, required JwtService jwt}) {
  final router = Router();
  final anyRole = authGuard(jwt);

  router.post(
    '/orders',
    authGuard(jwt, roles: {UserRole.buyer})((Request request) async {
      final auth = authenticatedUser(request);
      final body = await readJsonObject(request);
      final input = CheckoutInput.parse(body);

      final order = await createOrder(
        db,
        buyerId: auth.id,
        items: input.items,
        fulfillment: input.fulfillment,
        deliveryAddress: input.deliveryAddress,
        note: input.note,
        promoId: input.promoId,
      );

      return ApiResponse.created({
        'order': await orderJsonById(db, order.id, viewerRole: auth.role),
      });
    }),
  );

  /// Hitung total sebelum memesan. Dipakai halaman checkout supaya pembeli
  /// melihat ongkir & potongan promo — angkanya tetap dari server.
  router.post(
    '/orders/estimate',
    authGuard(jwt)((Request request) async {
      final auth = authenticatedUser(request);
      final body = await readJsonObject(request);
      final input = CheckoutInput.parse(body, requireAddress: false);

      final buyer = await (db.select(
        db.users,
      )..where((t) => t.id.equals(auth.id))).getSingleOrNull();
      if (buyer == null) {
        throw const ApiException(401, 'Sesi tidak valid. Silakan login ulang.',
            code: 'unauthorized');
      }

      final quote = await quoteOrder(
        db,
        buyer: buyer,
        items: input.items,
        fulfillment: input.fulfillment,
        promoId: input.promoId,
      );

      return ApiResponse.ok({
        'estimate': {
          'subtotal': quote.subtotal,
          'discount': quote.discount,
          'deliveryFee': quote.deliveryFee,
          'totalPrice': quote.total,
          'promoId': quote.promo?.id,
          'promoTitle': quote.promo?.title,
          'promoReason': quote.promoReason,
          'merchantId': quote.merchant.id,
          'merchantName': quote.merchant.storeName,
          'merchantAddress': quote.merchant.address,
          'promos': await availablePromos(
            db,
            buyer: buyer,
            subtotal: quote.subtotal,
            deliveryFee: quote.deliveryFee,
            isDelivery: input.fulfillment == 'delivery',
          ),
          'items': [
            for (final line in quote.lines)
              {
                'foodId': line.food.id,
                'foodName': line.food.name,
                'quantity': line.quantity,
                'unitPrice': line.food.discountPrice,
                'lineTotal': line.food.discountPrice * line.quantity,
              },
          ],
        },
      });
    }),
  );

  router.get(
    '/orders',
    anyRole((Request request) async {
      final auth = authenticatedUser(request);

      List<int>? allowedFoodIds;
      switch (auth.role) {
        case UserRole.buyer:
          break;
        case UserRole.merchant:
          final merchant = await merchantOf(db, auth.id);
          if (merchant == null) {
            return ApiResponse.ok({'orders': <Object>[], 'count': 0});
          }
          allowedFoodIds =
              await (db.select(db.surplusFoods)
                    ..where((t) => t.merchantId.equals(merchant.id)))
                  .map((t) => t.id)
                  .get();
          if (allowedFoodIds.isEmpty) {
            return ApiResponse.ok({'orders': <Object>[], 'count': 0});
          }
        case UserRole.admin:
          break;
      }

      final statement = db.select(db.orders)
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]);

      if (auth.role == UserRole.buyer) {
        statement.where((t) => t.buyerId.equals(auth.id));
      } else if (allowedFoodIds != null) {
        statement.where((t) => t.foodId.isIn(allowedFoodIds!));
      }

      // Filter periode opsional, sama seperti statistik dashboard.
      final range = readDateRange(request);
      final timeScope = rangeScope(range, db.orders.createdAt);
      if (timeScope != null) statement.where((_) => timeScope);

      final rows = await statement.get();
      final orders = <Map<String, dynamic>>[];
      for (final row in rows) {
        orders.add(await orderJsonById(db, row.id, viewerRole: auth.role));
      }
      return ApiResponse.ok({'orders': orders, 'count': orders.length});
    }),
  );

  router.get(
    '/orders/<id>',
    anyRole((Request request) async {
      final auth = authenticatedUser(request);
      final orderId = int.tryParse(request.params['id'] ?? '');

      final order = orderId == null ? null : await _orderById(db, orderId);
      if (order == null || !await mayView(db, auth, order)) {
        throw const ApiException(404, 'Pesanan tidak ditemukan.');
      }
      return ApiResponse.ok({
        'order': await orderJsonById(db, orderId!, viewerRole: auth.role),
      });
    }),
  );

  // Toko menerima pesanan. Sebelum ini pesanan hanya "menunggu" — pembeli
  // belum tahu apakah toko sanggup memenuhi.
  router.post(
    '/orders/<id>/accept',
    authGuard(jwt, roles: {UserRole.merchant, UserRole.admin})((
      Request request,
    ) async {
      final auth = authenticatedUser(request);
      final orderId = int.tryParse(request.params['id'] ?? '');
      final order = orderId == null ? null : await _orderById(db, orderId);
      if (order == null || !await mayView(db, auth, order)) {
        throw const ApiException(404, 'Pesanan tidak ditemukan.');
      }
      // Alur: bayar dulu, baru toko menerima. Pesanan tunai (pickup) tetap
      // `unpaid` sampai dibayar, jadi toko tidak dipaksa menerima pesanan
      // yang belum dibayar.
      if (order.paymentStatus != 'paid') {
        throw const ApiException(
          409,
          'Pesanan belum dibayar, belum bisa diterima.',
          code: 'unpaid',
        );
      }
      if (!await _setStatus(
        db,
        orderId: orderId!,
        from: OrderStatus.pending,
        to: OrderStatus.preparing,
      )) {
        throw const ApiException(
          409,
          'Pesanan sudah diproses atau dibatalkan. Muat ulang halaman.',
          code: 'invalid_status',
        );
      }
      return ApiResponse.ok({
        'order': await orderJsonById(db, orderId, viewerRole: auth.role),
      });
    }),
  );

  // Toko menandai pesanan siap. Setelah ini pembeli yang menyelesaikan dengan
  // kode — toko tidak bisa lagi membatalkan.
  router.post(
    '/orders/<id>/ready',
    authGuard(jwt, roles: {UserRole.merchant, UserRole.admin})((
      Request request,
    ) async {
      final auth = authenticatedUser(request);
      final orderId = int.tryParse(request.params['id'] ?? '');
      final order = orderId == null ? null : await _orderById(db, orderId);
      if (order == null || !await mayView(db, auth, order)) {
        throw const ApiException(404, 'Pesanan tidak ditemukan.');
      }
      if (!await _setStatus(
        db,
        orderId: orderId!,
        from: OrderStatus.preparing,
        to: OrderStatus.ready,
      )) {
        throw const ApiException(
          409,
          'Pesanan belum diterima toko atau sudah berubah status.',
          code: 'invalid_status',
        );
      }
      return ApiResponse.ok({
        'order': await orderJsonById(db, orderId, viewerRole: auth.role),
      });
    }),
  );

  // Pembeli menyelesaikan pesanan dengan kode yang diberikan toko/driver.
  // Kode tidak lagi dipakai untuk menandai "sudah diambil" oleh toko: justru
  // pembeli yang memegang bukti serah-terima.
  router.post(
    '/orders/<id>/complete',
    authGuard(jwt, roles: {UserRole.buyer})((Request request) async {
      final auth = authenticatedUser(request);
      final body = await readJsonObject(request);
      final code = requireString(body, 'pickupCode', maxLength: 40);
      final orderId = int.tryParse(request.params['id'] ?? '');

      final order = orderId == null ? null : await _orderById(db, orderId);
      if (order == null || order.buyerId != auth.id) {
        throw const ApiException(404, 'Pesanan tidak ditemukan.');
      }
      if (order.status != OrderStatus.ready) {
        throw const ApiException(
          409,
          'Pesanan belum siap dikonfirmasi. Tunggu toko menandainya siap.',
          code: 'invalid_status',
        );
      }
      if (order.pickupCode != code.trim().toUpperCase()) {
        throw const ApiException(
          422,
          'Kode pesanan tidak cocok. Minta kode terbaru ke toko.',
          code: 'pickup_code_mismatch',
        );
      }

      await db
          .update(db.orders)
          .replace(order.copyWith(status: OrderStatus.completed));
      return ApiResponse.ok({
        'order': await orderJsonById(db, orderId!, viewerRole: auth.role),
      });
    }),
  );

  router.post(
    '/orders/<id>/cancel',
    anyRole((Request request) async {
      final auth = authenticatedUser(request);
      final orderId = int.tryParse(request.params['id'] ?? '');
      final order = orderId == null ? null : await _orderById(db, orderId);
      if (order == null || !await mayView(db, auth, order)) {
        throw const ApiException(404, 'Pesanan tidak ditemukan.');
      }
      // Setelah `ready`, pesanan sudah disiapkan: membatalkan berarti makanan
      // terbuang. Toko dapat menolak lewat tombol Batalkan sebelum itu.
      if (order.status != OrderStatus.pending &&
          order.status != OrderStatus.preparing) {
        throw const ApiException(
          409,
          'Pesanan sudah siap. Selesaikan dengan kode, bukan dibatalkan.',
          code: 'invalid_status',
        );
      }

      // Status dan pengembalian kuota harus terjadi bersama: kalau salah satu
      // gagal, kuota bisa hilang atau dobel.
      await db.transaction(() async {
        final changed = await _setStatus(
          db,
          orderId: orderId!,
          from: order.status,
          to: OrderStatus.cancelled,
        );
        if (!changed) {
          throw const ApiException(
            409,
            'Pesanan sudah berubah status. Muat ulang halaman.',
            code: 'invalid_status',
          );
        }
        // Setiap makanan di pesanan mendapat kuotanya kembali.
        for (final item in await _itemsOf(db, orderId)) {
          await (db.update(
            db.surplusFoods,
          )..where((t) => t.id.equals(item.foodId))).write(
            SurplusFoodsCompanion.custom(
              quota: db.surplusFoods.quota + Variable<int>(item.quantity),
            ),
          );
        }
      });

      return ApiResponse.ok({
        'order': await orderJsonById(db, orderId!, viewerRole: auth.role),
      });
    }),
  );

  /// Simulasi pelunasan QRIS.
  ///
  /// Tidak ada penyedia pembayaran yang dipanggil: server hanya menandai
  /// `paid` milik pembeli sendiri, sekali. Mengganti ke Midtrans = ganti
  /// handler ini, bukan skema database.
  router.post(
    '/orders/<id>/pay',
    authGuard(jwt, roles: {UserRole.buyer})((Request request) async {
      final auth = authenticatedUser(request);
      final orderId = int.tryParse(request.params['id'] ?? '');

      final order = orderId == null ? null : await _orderById(db, orderId);
      if (order == null || order.buyerId != auth.id) {
        throw const ApiException(404, 'Pesanan tidak ditemukan.');
      }
      if (order.status != OrderStatus.pending) {
        throw const ApiException(
          409,
          'Hanya pesanan yang menunggu konfirmasi toko yang bisa dibayar.',
          code: 'invalid_status',
        );
      }
      if (order.paymentStatus == 'paid') {
        throw const ApiException(
          409,
          'Pesanan ini sudah dibayar.',
          code: 'already_paid',
        );
      }

      await db
          .update(db.orders)
          .replace(order.copyWith(paymentStatus: 'paid'));

      return ApiResponse.ok({
        'order': await orderJsonById(db, orderId!, viewerRole: auth.role),
      });
    }),
  );

  return router;
}

/// Satu baris keranjang yang diminta klien: id makanan + jumlah.
class CheckoutItem {
  const CheckoutItem(this.foodId, this.quantity);

  final int foodId;
  final int quantity;
}

/// Body checkout. `items` (multi-makanan) diutamakan; `foodId`+`quantity`
/// tetap diterima supaya klien lama dan test lama tidak pecah.
class CheckoutInput {
  const CheckoutInput({
    required this.items,
    required this.fulfillment,
    this.deliveryAddress,
    this.note,
    this.promoId,
  });

  final List<CheckoutItem> items;
  final String fulfillment;
  final String? deliveryAddress;
  final String? note;
  final int? promoId;

  factory CheckoutInput.parse(Map<String, dynamic> body, {bool requireAddress = true}) {
    final rawItems = body['items'];
    final items = <CheckoutItem>[];

    if (rawItems != null) {
      if (rawItems is! List || rawItems.isEmpty) {
        throw const ApiException(
          422,
          'Field "items" harus berisi minimal satu makanan.',
          code: 'invalid_items',
        );
      }
      if (rawItems.length > 20) {
        throw const ApiException(
          422,
          'Maksimal 20 jenis makanan per pesanan.',
          code: 'invalid_items',
        );
      }
      for (final raw in rawItems) {
        if (raw is! Map) {
          throw const ApiException(
            422,
            'Setiap item harus berupa objek.',
            code: 'invalid_items',
          );
        }
        final map = raw.cast<String, dynamic>();
        items.add(
          CheckoutItem(
            requireInt(map, 'foodId', min: 1, max: 1 << 31),
            requireInt(map, 'quantity', min: 1, max: 100),
          ),
        );
      }
    } else {
      items.add(
        CheckoutItem(
          requireInt(body, 'foodId', min: 1, max: 1 << 31),
          requireInt(body, 'quantity', min: 1, max: 100),
        ),
      );
    }

    // Makanan yang sama dua kali di keranjang digabung, bukan ditolak: itu
    // yang diharapkan pembeli saat menambah dua kali dari halaman detail.
    final merged = <int, int>{};
    for (final item in items) {
      merged[item.foodId] = (merged[item.foodId] ?? 0) + item.quantity;
    }
    final deduped = [
      for (final e in merged.entries) CheckoutItem(e.key, e.value),
    ];

    final fulfillmentRaw = body['fulfillment'];
    final fulfillment = fulfillmentRaw == null
        ? 'pickup'
        : requireString(body, 'fulfillment', maxLength: 20);
    if (fulfillment != 'pickup' && fulfillment != 'delivery') {
      throw const ApiException(
        422,
        'Field "fulfillment" harus "pickup" atau "delivery".',
        code: 'invalid_fulfillment',
      );
    }

    String? deliveryAddress;
    if (fulfillment == 'delivery' && requireAddress) {
      deliveryAddress = requireString(
        body,
        'deliveryAddress',
        maxLength: 400,
      );
    } else if (body['deliveryAddress'] is String &&
        (body['deliveryAddress'] as String).trim().isNotEmpty) {
      deliveryAddress = requireString(body, 'deliveryAddress', maxLength: 400);
    }

    final noteRaw = body['note'];
    final note = noteRaw == null ? null : requireString(body, 'note', maxLength: 300);

    final promoRaw = body['promoId'];
    final promoId = promoRaw == null
        ? null
        : requireInt(body, 'promoId', min: 1, max: 1 << 31);

    return CheckoutInput(
      items: deduped,
      fulfillment: fulfillment,
      deliveryAddress: deliveryAddress,
      note: note,
      promoId: promoId,
    );
  }
}

/// Rincian harga satu pesanan, dihitung **seluruhnya** di server.
class OrderQuote {
  const OrderQuote({
    required this.merchant,
    required this.lines,
    required this.subtotal,
    required this.deliveryFee,
    required this.discount,
    required this.total,
    this.promo,
    this.promoReason,
  });

  final Merchant merchant;
  final List<({SurplusFood food, int quantity})> lines;
  final int subtotal;
  final int deliveryFee;
  final int discount;
  final int total;
  final Promo? promo;
  final String? promoReason;
}

/// Validasi keranjang: semua makanan dari satu toko, aktif, dan cukup kuota.
///
/// Harga **selalu** dari database, tidak pernah dari klien.
Future<OrderQuote> quoteOrder(
  AppDatabase db, {
  required User buyer,
  required List<CheckoutItem> items,
  required String fulfillment,
  int? promoId,
}) async {
  final foods = <SurplusFood>[];
  for (final item in items) {
    final food = await (db.select(
      db.surplusFoods,
    )..where((t) => t.id.equals(item.foodId))).getSingleOrNull();
    if (food == null || !food.isActive) {
      throw const ApiException(404, 'Ada makanan yang sudah tidak tersedia.');
    }
    if (food.quota < item.quantity) {
      throw ApiException(
        409,
        'Kuota ${food.name} tersisa ${food.quota}, tidak cukup untuk '
            '${item.quantity} porsi.',
        code: 'insufficient_quota',
      );
    }
    foods.add(food);
  }

  final merchantIds = foods.map((f) => f.merchantId).toSet();
  if (merchantIds.length != 1) {
    throw const ApiException(
      422,
      'Satu pesanan hanya boleh berisi makanan dari satu toko.',
      code: 'mixed_merchants',
    );
  }

  final merchant = await (db.select(
    db.merchants,
  )..where((t) => t.id.equals(merchantIds.single))).getSingle();

  final subtotal = [
    for (var i = 0; i < foods.length; i++)
      foods[i].discountPrice * items[i].quantity,
  ].fold(0, (a, b) => a + b);

  final isDelivery = fulfillment == 'delivery';
  final deliveryFee = isDelivery ? merchant.deliveryFee : 0;
  if (isDelivery && merchant.deliveryFee <= 0) {
    throw const ApiException(
      409,
      'Toko ini belum menyediakan layanan antar.',
      code: 'delivery_unavailable',
    );
  }

  Promo? promo;
  String? promoReason;
  var discount = 0;
  if (promoId != null) {
    promo = await (db.select(
      db.promos,
    )..where((t) => t.id.equals(promoId))).getSingleOrNull();
    if (promo == null) {
      throw const ApiException(404, 'Promo tidak ditemukan.');
    }
    final evaluated = await evaluatePromo(
      db,
      promo: promo,
      buyer: buyer,
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      isDelivery: isDelivery,
    );
    if (!evaluated.eligible) {
      promoReason = evaluated.reason;
      promo = null;
    } else {
      discount = evaluated.discount;
    }
  }

  final capped = discount > subtotal + deliveryFee
      ? subtotal + deliveryFee
      : discount;

  return OrderQuote(
    merchant: merchant,
    lines: [
      for (var i = 0; i < foods.length; i++)
        (food: foods[i], quantity: items[i].quantity),
    ],
    subtotal: subtotal,
    deliveryFee: deliveryFee,
    discount: capped,
    total: subtotal + deliveryFee - capped,
    promo: promo,
    promoReason: promoReason,
  );
}

/// Potong kuota **dan** buat pesanan dalam satu transaksi.
///
/// Pemotongan memakai `UPDATE … WHERE quota >= ?`, jadi cek dan tulis terjadi
/// di satu statement. Dua pembeli yang berebut unit terakhir tidak bisa
/// sama-sama menang: yang kedua mendapat 0 baris terpengaruh.
Future<Order> createOrder(
  AppDatabase db, {
  required int buyerId,
  required List<CheckoutItem> items,
  String fulfillment = 'pickup',
  String? deliveryAddress,
  String? note,
  int? promoId,
}) {
  return db.transaction(() async {
    final buyer = await (db.select(
      db.users,
    )..where((t) => t.id.equals(buyerId))).getSingle();

    final quote = await quoteOrder(
      db,
      buyer: buyer,
      items: items,
      fulfillment: fulfillment,
      promoId: promoId,
    );

    for (final line in quote.lines) {
      final reserved =
          await (db.update(db.surplusFoods)
                ..where((t) => t.id.equals(line.food.id))
                ..where((t) => t.quota.isBiggerOrEqualValue(line.quantity)))
              .write(
                SurplusFoodsCompanion.custom(
                  quota: db.surplusFoods.quota - Variable<int>(line.quantity),
                ),
              );
      if (reserved == 0) {
        // Kalah balapan dengan request lain di antara SELECT dan UPDATE.
        throw ApiException(
          409,
          'Kuota ${line.food.name} baru saja habis. Silakan pilih makanan lain.',
          code: 'insufficient_quota',
        );
      }
    }

    final first = quote.lines.first;
    final totalQuantity = quote.lines.fold(0, (a, l) => a + l.quantity);

    // PickupCode unik di seluruh tabel. Tabrakan sangat jarang, tapi kalau
    // terjadi harus dicoba ulang, bukan gagal 500.
    var attempt = 0;
    while (true) {
      attempt++;
      try {
        final order = await db.into(db.orders).insertReturning(
              OrdersCompanion.insert(
                buyerId: buyerId,
                foodId: first.food.id,
                quantity: totalQuantity,
                totalPrice: quote.total,
                subtotal: Value(quote.subtotal),
                discount: Value(quote.discount),
                deliveryFee: Value(quote.deliveryFee),
                fulfillment: Value(fulfillment),
                deliveryAddress: Value(deliveryAddress),
                note: Value(note),
                promoId: Value(quote.promo?.id),
                pickupCode: PickupCode.generate(),
              ),
            );

        for (final line in quote.lines) {
          await db.into(db.orderItems).insert(
                OrderItemsCompanion.insert(
                  orderId: order.id,
                  foodId: line.food.id,
                  foodName: line.food.name,
                  quantity: line.quantity,
                  unitPrice: line.food.discountPrice,
                  lineTotal: line.food.discountPrice * line.quantity,
                ),
              );
        }
        return order;
      } catch (_) {
        if (attempt >= PickupCode.maxAttempts) rethrow;
      }
    }
  });
}

/// Ubah status hanya kalau status saat ini masih [from].
///
/// `false` berarti request lain lebih dulu mengubahnya.
Future<bool> _setStatus(
  AppDatabase db, {
  required int orderId,
  required OrderStatus from,
  required OrderStatus to,
}) async {
  final changed =
      await (db.update(db.orders)
            ..where((t) => t.id.equals(orderId))
            ..where((t) => t.status.equalsValue(from)))
          .write(OrdersCompanion(status: Value(to)));
  return changed > 0;
}

Future<Order?> _orderById(AppDatabase db, int id) {
  return (db.select(
    db.orders,
  )..where((t) => t.id.equals(id))).getSingleOrNull();
}

Future<List<OrderItem>> _itemsOf(AppDatabase db, int orderId) {
  return (db.select(db.orderItems)
        ..where((t) => t.orderId.equals(orderId))
        ..orderBy([(t) => OrderingTerm.asc(t.id)]))
      .get();
}

/// Pembeli hanya boleh melihat pesanannya sendiri; merchant hanya pesanan di
/// tokonya; admin semua. Selain itu 404 (bukan 403) supaya keberadaan pesanan
/// orang lain tidak bocor.
Future<bool> mayView(AppDatabase db, AuthUser auth, Order order) async {
  switch (auth.role) {
    case UserRole.admin:
      return true;
    case UserRole.buyer:
      return order.buyerId == auth.id;
    case UserRole.merchant:
      final merchant = await merchantOf(db, auth.id);
      if (merchant == null) return false;
      final items = await _itemsOf(db, order.id);
      final foodIds = items.isEmpty ? [order.foodId] : items.map((i) => i.foodId).toList();
      final owned = await (db.select(db.surplusFoods)
            ..where((t) => t.id.isIn(foodIds))
            ..where((t) => t.merchantId.equals(merchant.id)))
          .get();
      return owned.isNotEmpty;
  }
}

/// Merakit JSON pesanan lengkap dengan nama pembeli, makanan, dan toko.
///
/// [viewerRole] menentukan apakah `pickupCode` ikut dikirim. Hanya pembeli
/// pemilik pesanan yang boleh melihatnya — lihat [orderJson].
Future<Map<String, dynamic>> orderJsonById(
  AppDatabase db,
  int orderId, {
  UserRole? viewerRole,
}) async {
  final order = await _orderById(db, orderId);
  if (order == null) throw StateError('Order $orderId hilang setelah dibuat.');

  final buyer = await (db.select(
    db.users,
  )..where((t) => t.id.equals(order.buyerId))).getSingleOrNull();

  final items = await _itemsOf(db, orderId);

  final firstFood = await (db.select(
    db.surplusFoods,
  )..where((t) => t.id.equals(order.foodId))).getSingleOrNull();

  final merchant = firstFood == null
      ? null
      : await (db.select(
          db.merchants,
        )..where((t) => t.id.equals(firstFood.merchantId))).getSingleOrNull();

  final promo = order.promoId == null
      ? null
      : await (db.select(
          db.promos,
        )..where((t) => t.id.equals(order.promoId!))).getSingleOrNull();

  return orderJson(
    order,
    buyerName: buyer?.name ?? 'Pembeli',
    foodName: items.isNotEmpty
        ? items.first.foodName
        : (firstFood?.name ?? 'Makanan surplus'),
    merchantId: merchant?.id,
    merchantName: merchant?.storeName ?? 'Mitra Food Rescue',
    merchantAddress: merchant?.address,
    items: items,
    promoTitle: promo?.title,
    // Kode baru ditampilkan setelah pesanan siap: pembeli memasukkannya untuk
    // konfirmasi terima, toko membacakannya sebagai bukti serah-terima.
    // Sebelum siap, kode disembunyikan supaya konfirmasi tidak bisa "ditebak".
    includePickupCode:
        order.status == OrderStatus.completed ||
        (viewerRole != UserRole.buyer && order.status == OrderStatus.ready),
  );
}
