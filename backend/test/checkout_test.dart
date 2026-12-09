import 'package:drift/drift.dart' show Value;
import 'package:food_rescue_backend/db/database.dart';
import 'package:test/test.dart';

import 'food_test.dart' show CatalogFixture;
import 'support.dart';

/// Checkout, ongkir, dan promo dinilai **di server**: klien tidak pernah
/// mengirim nominal diskon atau ongkir.
void main() {
  configureDriftForTests();
  late TestApi api;
  late CatalogFixture fixture;
  late String merchantToken;
  late int foodId;
  late int drinkId;

  setUp(() async {
    api = TestApi();
    fixture = CatalogFixture(api);
    (merchantToken, _) = await fixture.merchant();
    foodId = await fixture.food(
      merchantToken,
      name: 'Roti Sisa',
      quota: 5,
      discountPrice: 8000,
    );
    drinkId = await fixture.food(
      merchantToken,
      name: 'Jus Sisa',
      quota: 5,
      discountPrice: 5000,
    );
    // Ongkir tetap Rp 7.000 untuk toko ini.
    await api.request(
      'PUT',
      '/merchants/me',
      token: merchantToken,
      body: {
        'storeName': 'Warung Bu Siti',
        'address': 'Jl. Melati 12, Depok',
        'deliveryFee': 7000,
      },
    );
  });
  tearDown(() => api.close());

  Future<Map<String, dynamic>> checkout(
    String token,
    Map<String, dynamic> body,
  ) async {
    final response = await api.request('POST', '/orders', token: token, body: body);
    return {'status': response.statusCode, 'body': await api.json(response)};
  }

  group('checkout multi-item', () {
    test('dua makanan dari satu toko → satu pesanan, total dari server', () async {
      final (buyer, _, _) = await registerAndLogin(api);

      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 2},
          {'foodId': drinkId, 'quantity': 1},
        ],
      });

      expect(result['status'], 201, reason: result['body'].toString());
      final order = (result['body'] as Map)['order'] as Map;
      expect(order['subtotal'], 21000); // 8000×2 + 5000
      expect(order['deliveryFee'], 0);
      expect(order['discount'], 0);
      expect(order['totalPrice'], 21000);
      expect(order['fulfillment'], 'pickup');
      expect((order['items'] as List), hasLength(2));
      expect(order['quantity'], 3, reason: 'total porsi');

      // Kuota masing-masing makanan berkurang.
      final foods = await api.db.select(api.db.surplusFoods).get();
      expect(foods.firstWhere((f) => f.id == foodId).quota, 3);
      expect(foods.firstWhere((f) => f.id == drinkId).quota, 4);
    });

    test('makanan dari dua toko berbeda → 422', () async {
      final (lain, _) = await fixture.merchant(
        email: 'lain@example.com',
        storeName: 'Toko Lain',
      );
      final otherFood = await fixture.food(lain, name: 'Kue Lain');

      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
          {'foodId': otherFood, 'quantity': 1},
        ],
      });

      expect(result['status'], 422);
      expect(await api.db.select(api.db.orders).get(), isEmpty);
    });

    test('makanan sama dua kali digabung, bukan error', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
          {'foodId': foodId, 'quantity': 2},
        ],
      });

      expect(result['status'], 201);
      final order = (result['body'] as Map)['order'] as Map;
      expect(order['quantity'], 3);
      expect((order['items'] as List), hasLength(1));
    });

    test('batal multi-item mengembalikan kuota SEMUA makanan', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final created = await api.json(await api.request(
        'POST',
        '/orders',
        token: buyer,
        body: {
          'items': [
            {'foodId': foodId, 'quantity': 2},
            {'foodId': drinkId, 'quantity': 1},
          ],
        },
      ));
      final orderId = (created['order'] as Map)['id'];

      await api.request('POST', '/orders/$orderId/cancel', token: buyer);

      final foods = await api.db.select(api.db.surplusFoods).get();
      expect(foods.firstWhere((f) => f.id == foodId).quota, 5);
      expect(foods.firstWhere((f) => f.id == drinkId).quota, 5);
    });
  });

  group('pickup vs delivery', () {
    test('pickup default, ongkir 0', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
      });
      final order = (result['body'] as Map)['order'] as Map;
      expect(order['fulfillment'], 'pickup');
      expect(order['deliveryFee'], 0);
      expect(order['deliveryAddress'], isNull);
    });

    test('delivery tanpa alamat → 422', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'fulfillment': 'delivery',
      });
      expect(result['status'], 422);
    });

    test('delivery pakai ongkir dari toko, bukan dari klien', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'fulfillment': 'delivery',
        'deliveryAddress': 'Jl. Kenanga 3, Depok',
        'deliveryFee': 1, // harus diabaikan
      });

      expect(result['status'], 201, reason: result['body'].toString());
      final order = (result['body'] as Map)['order'] as Map;
      expect(order['deliveryFee'], 7000);
      expect(order['totalPrice'], 15000);
      expect(order['deliveryAddress'], 'Jl. Kenanga 3, Depok');
    });

    test('toko tanpa ongkir → delivery ditolak 409', () async {
      final (murah, _) = await fixture.merchant(
        email: 'murah@example.com',
        storeName: 'Toko Tanpa Antar',
      );
      final food = await fixture.food(murah, name: 'Nasi Sisa');

      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': food, 'quantity': 1},
        ],
        'fulfillment': 'delivery',
        'deliveryAddress': 'Jl. Mawar 1',
      });

      expect(result['status'], 409);
      expect(
        ((result['body'] as Map)['error'] as Map)['code'],
        'delivery_unavailable',
      );
    });

    test('catatan pesanan tersimpan dan dikembalikan', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'note': 'Tanpa sambal ya',
      });
      final order = (result['body'] as Map)['order'] as Map;
      expect(order['note'], 'Tanpa sambal ya');
    });
  });

  group('estimasi checkout', () {
    test('estimate memberi rincian tanpa membuat pesanan', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final response = await api.request(
        'POST',
        '/orders/estimate',
        token: buyer,
        body: {
          'items': [
            {'foodId': foodId, 'quantity': 2},
          ],
          'fulfillment': 'delivery',
        },
      );

      final body = await api.json(response);
      expect(response.statusCode, 200, reason: body.toString());
      final est = body['estimate'] as Map;
      expect(est['subtotal'], 16000);
      expect(est['deliveryFee'], 7000);
      expect(est['totalPrice'], 23000);
      expect(est['merchantAddress'], 'Jl. Melati 12, Depok');
      expect(await api.db.select(api.db.orders).get(), isEmpty);
    });
  });

  group('promo', () {
    late String adminToken;

    setUp(() async {
      adminToken = await createAdminToken(api, email: 'adm@example.com');
    });

    Future<Map<String, dynamic>> createPromo(Map<String, dynamic> body) async {
      final response = await api.request(
        'POST',
        '/admin/promos',
        token: adminToken,
        body: body,
      );
      final json = await api.json(response);
      expect(response.statusCode, 201, reason: json.toString());
      return json['promo'] as Map<String, dynamic>;
    }

    test('persen: potongan dihitung di server + batas maksimal', () async {
      final promo = await createPromo({
        'title': 'Diskon 20%',
        'type': 'percent',
        'value': 20,
        'maxDiscount': 3000,
      });

      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 2},
        ],
        'promoId': promo['id'],
      });

      expect(result['status'], 201, reason: result['body'].toString());
      final order = (result['body'] as Map)['order'] as Map;
      // 20% × 16.000 = 3.200, dibatasi 3.000.
      expect(order['discount'], 3000);
      expect(order['totalPrice'], 13000);
      expect(order['promoTitle'], 'Diskon 20%');
    });

    test('nominal tidak boleh melebihi subtotal', () async {
      final promo = await createPromo({
        'title': 'Potong 50rb',
        'type': 'nominal',
        'value': 50000,
      });

      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'promoId': promo['id'],
      });

      final order = (result['body'] as Map)['order'] as Map;
      expect(order['discount'], 8000);
      expect(order['totalPrice'], 0);
    });

    test('minimal belanja tidak terpenuhi → promo ditolak', () async {
      final promo = await createPromo({
        'title': 'Min 50rb',
        'type': 'nominal',
        'value': 5000,
        'minSpend': 50000,
      });

      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'promoId': promo['id'],
      });

      final order = (result['body'] as Map)['order'] as Map;
      expect(order['discount'], 0);
      expect(order['promoId'], isNull);
    });

    test('alasan promo memakai rupiah berformat, bukan angka mentah', () async {
      await createPromo({
        'title': 'Min 50rb',
        'type': 'nominal',
        'value': 5000,
        'minSpend': 50000,
      });

      final (buyer, _, _) = await registerAndLogin(api);
      final response = await api.request(
        'POST',
        '/orders/estimate',
        token: buyer,
        body: {
          'items': [
            {'foodId': foodId, 'quantity': 1},
          ],
        },
      );
      final estimate =
          (await api.json(response))['estimate'] as Map<String, dynamic>;
      final promos = (estimate['promos'] as List).cast<Map<String, dynamic>>();
      final reason = promos.single['reason'] as String?;

      // P13: dulu "Rp 50000" - pembeli melihat angka tanpa pemisah ribuan.
      expect(reason, contains('Rp 50.000'));
      expect(reason, isNot(contains('Rp 50000')));
    });

    test('promo nonaktif tidak dipakai walau id dikirim', () async {
      final promo = await createPromo({
        'title': 'Nanti',
        'type': 'percent',
        'value': 10,
      });
      await api.request(
        'PATCH',
        '/admin/promos/${promo['id']}',
        token: adminToken,
        body: {'isActive': false},
      );

      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'promoId': promo['id'],
      });
      expect(((result['body'] as Map)['order'] as Map)['discount'], 0);
    });

    test('gratis ongkir hanya untuk delivery', () async {
      final promo = await createPromo({
        'title': 'Gratis ongkir',
        'type': 'freeDelivery',
        'value': 1,
      });

      final (buyer, _, _) = await registerAndLogin(api);
      final pickup = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'promoId': promo['id'],
      });
      expect(((pickup['body'] as Map)['order'] as Map)['discount'], 0);

      final delivery = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'fulfillment': 'delivery',
        'deliveryAddress': 'Jl. Melati 12',
        'promoId': promo['id'],
      });
      final order = (delivery['body'] as Map)['order'] as Map;
      expect(order['discount'], 7000);
      expect(order['totalPrice'], 8000);
    });

    test('hanya akun baru: akun lama tidak eligible', () async {
      final promo = await createPromo({
        'title': 'Khusus akun baru',
        'type': 'percent',
        'value': 25,
        'newAccountDays': 7,
      });

      final (buyer, _, _) = await registerAndLogin(api);
      // Mundurkan tanggal daftar 30 hari.
      await (api.db.update(
        api.db.users,
      )..where((t) => t.email.equals('buyer@example.com'))).write(
        UsersCompanion(
          createdAt: Value(
            DateTime.now().subtract(const Duration(days: 30)),
          ),
        ),
      );

      final response = await api.request(
        'POST',
        '/orders/estimate',
        token: buyer,
        body: {
          'items': [
            {'foodId': foodId, 'quantity': 1},
          ],
          'promoId': promo['id'],
        },
      );
      final est = (await api.json(response))['estimate'] as Map;
      expect(est['discount'], 0);
      expect(est['promoReason'], isNotNull);
    });

    test('hanya pesanan pertama: pembeli yang pernah memesan ditolak', () async {
      final promo = await createPromo({
        'title': 'Pesanan pertama',
        'type': 'percent',
        'value': 15,
        'firstOrderOnly': true,
      });

      final (buyer, _, _) = await registerAndLogin(api);
      await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
      });

      final second = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'promoId': promo['id'],
      });
      expect(((second['body'] as Map)['order'] as Map)['discount'], 0);
    });

    test('batas pemakaian per user ditegakkan', () async {
      final promo = await createPromo({
        'title': 'Sekali saja',
        'type': 'nominal',
        'value': 1000,
        'maxUsesPerUser': 1,
      });

      final (buyer, _, _) = await registerAndLogin(api);
      final first = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'promoId': promo['id'],
      });
      expect(((first['body'] as Map)['order'] as Map)['discount'], 1000);

      final second = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'promoId': promo['id'],
      });
      expect(((second['body'] as Map)['order'] as Map)['discount'], 0);
    });

    test('promo kedaluwarsa diabaikan', () async {
      final promo = await createPromo({
        'title': 'Kemarin',
        'type': 'percent',
        'value': 50,
        'validUntil': DateTime.now()
            .subtract(const Duration(days: 1))
            .toUtc()
            .toIso8601String(),
      });

      final (buyer, _, _) = await registerAndLogin(api);
      final result = await checkout(buyer, {
        'items': [
          {'foodId': foodId, 'quantity': 1},
        ],
        'promoId': promo['id'],
      });
      expect(((result['body'] as Map)['order'] as Map)['discount'], 0);
    });

    test('estimate menampilkan daftar promo + alasan tidak eligible', () async {
      await createPromo({
        'title': 'Diskon 10%',
        'type': 'percent',
        'value': 10,
      });
      await createPromo({
        'title': 'Minimal 1 juta',
        'type': 'percent',
        'value': 10,
        'minSpend': 1000000,
      });

      final (buyer, _, _) = await registerAndLogin(api);
      final response = await api.request(
        'POST',
        '/orders/estimate',
        token: buyer,
        body: {
          'items': [
            {'foodId': foodId, 'quantity': 1},
          ],
        },
      );
      final est = (await api.json(response))['estimate'] as Map;
      final promos = est['promos'] as List;
      expect(promos, hasLength(2));

      final eligible = promos.where((p) => (p as Map)['eligible'] == true);
      expect(eligible, hasLength(1));
      final blocked = promos.firstWhere((p) => (p as Map)['eligible'] == false);
      expect((blocked as Map)['reason'], isNotNull);
    });

    test('buyer tidak bisa membuat promo → 403', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final response = await api.request(
        'POST',
        '/admin/promos',
        token: buyer,
        body: {'title': 'Nakal', 'type': 'percent', 'value': 90},
      );
      expect(response.statusCode, 403);
    });

    test('promo persen di atas 100 ditolak', () async {
      final response = await api.request(
        'POST',
        '/admin/promos',
        token: adminToken,
        body: {'title': 'Mustahil', 'type': 'percent', 'value': 150},
      );
      expect(response.statusCode, 422);
    });

    test('admin bisa mengubah alamat & ongkir toko', () async {
      final stores = await api.json(
        await api.request('GET', '/admin/users?role=merchant', token: adminToken),
      );
      final merchantId = ((stores['users'] as List).first as Map)['id'];

      final response = await api.request(
        'PATCH',
        '/admin/merchants/1',
        token: adminToken,
        body: {'address': 'Jl. Baru 99', 'deliveryFee': 9000},
      );
      expect(response.statusCode, 200, reason: merchantId.toString());

      final merchant = (await api.json(response))['merchant'] as Map;
      expect(merchant['address'], 'Jl. Baru 99');
      expect(merchant['deliveryFee'], 9000);
    });
  });

  group('pembayaran QRIS simulasi', () {
    test('pembeli menandai lunas → paymentStatus paid', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final created = await api.json(await api.request(
        'POST',
        '/orders',
        token: buyer,
        body: {
          'items': [
            {'foodId': foodId, 'quantity': 1},
          ],
        },
      ));
      final orderId = (created['order'] as Map)['id'];
      expect((created['order'] as Map)['paymentStatus'], 'unpaid');

      final response = await api.request(
        'POST',
        '/orders/$orderId/pay',
        token: buyer,
      );
      expect(response.statusCode, 200);
      expect(
        ((await api.json(response))['order'] as Map)['paymentStatus'],
        'paid',
      );
    });

    test('bayar dua kali → 409', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final created = await api.json(await api.request(
        'POST',
        '/orders',
        token: buyer,
        body: {
          'items': [
            {'foodId': foodId, 'quantity': 1},
          ],
        },
      ));
      final orderId = (created['order'] as Map)['id'];

      await api.request('POST', '/orders/$orderId/pay', token: buyer);
      final again =
          await api.request('POST', '/orders/$orderId/pay', token: buyer);
      expect(again.statusCode, 409);
    });

    test('orang lain tidak bisa melunasi pesanan kita → 404', () async {
      final (buyer, _, _) = await registerAndLogin(api);
      final created = await api.json(await api.request(
        'POST',
        '/orders',
        token: buyer,
        body: {
          'items': [
            {'foodId': foodId, 'quantity': 1},
          ],
        },
      ));
      final orderId = (created['order'] as Map)['id'];

      final (lain, _, _) = await registerAndLogin(api, email: 'lain@example.com');
      expect(
        (await api.request('POST', '/orders/$orderId/pay', token: lain))
            .statusCode,
        404,
      );
    });
  });
}
