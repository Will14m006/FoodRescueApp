import 'package:test/test.dart';

import 'food_test.dart' show CatalogFixture;
import 'support.dart';

/// Filter periode pada statistik admin & toko.
///
/// Pesanan dibuat lewat HTTP (jadi `createdAt` = sekarang), lalu rentang
/// disetel di sekitarnya untuk menguji batas inklusif dan penolakan input.
void main() {
  configureDriftForTests();
  late TestApi api;
  late CatalogFixture fixture;
  late String adminToken;
  late String buyerToken;
  late String merchantToken;
  late int foodId;

  setUp(() async {
    api = TestApi();
    fixture = CatalogFixture(api);
    adminToken = await createAdminToken(api);
    final registered = await registerAndLogin(api);
    buyerToken = registered.$1;
    (merchantToken, _) = await fixture.merchant();
    foodId = await fixture.food(merchantToken);
  });
  tearDown(() => api.close());

  Future<void> placeOrder() async {
    final response = await api.request(
      'POST',
      '/orders',
      token: buyerToken,
      body: {
        'foodId': foodId,
        'quantity': 2,
      },
    );
    expect(response.statusCode, 201);
  }

  Future<Map<String, dynamic>> stats(String path, {String? query}) async {
    final response = await api.request(
      'GET',
      query == null ? path : '$path?$query',
      token: path.startsWith('/admin') ? adminToken : merchantToken,
    );
    final body = await api.json(response);
    expect(response.statusCode, 200, reason: body.toString());
    return body;
  }

  String iso(DateTime value) => value.toUtc().toIso8601String();

  group('GET /admin/stats rentang tanggal', () {
    test('rentang hari ini menghitung pesanan baru', () async {
      await placeOrder();
      final now = DateTime.now().toUtc();

      final body = await stats(
        '/admin/stats',
        query: 'from=${iso(now.subtract(const Duration(days: 1)))}'
            '&to=${iso(now.add(const Duration(days: 1)))}',
      );

      expect((body['orders'] as Map)['total'], 1);
      expect(body['range'], isA<Map>());
    });

    test('rentang masa lalu → angka pesanan nol', () async {
      await placeOrder();
      final old = DateTime.utc(2020, 1, 10);

      final body = await stats(
        '/admin/stats',
        query: 'from=${iso(old)}'
            '&to=${iso(old.add(const Duration(days: 2)))}',
      );

      expect((body['orders'] as Map)['total'], 0);
      expect((body['orders'] as Map)['revenue'], 0);
      // Akun & toko tidak ikut tersaring karena bukan data bertanggal.
      expect((body['users'] as Map)['total'], greaterThan(0));
    });

    test('from > to ditolak 422', () async {
      final response = await api.request(
        'GET',
        '/admin/stats?from=2026-03-10T00:00:00Z&to=2026-03-01T00:00:00Z',
        token: adminToken,
      );
      expect(response.statusCode, 422);
      expect(
        ((await api.json(response))['error'] as Map)['code'],
        'invalid_range',
      );
    });

    test('tanggal tidak valid ditolak 422', () async {
      final response = await api.request(
        'GET',
        '/admin/stats?from=kemarin',
        token: adminToken,
      );
      expect(response.statusCode, 422);
      expect(
        ((await api.json(response))['error'] as Map)['code'],
        'invalid_from',
      );
    });
  });

  group('GET /merchants/me/stats rentang tanggal', () {
    test('rentang hari ini menghitung pesanan baru', () async {
      await placeOrder();
      final now = DateTime.now().toUtc();

      final body = await stats(
        '/merchants/me/stats',
        query: 'from=${iso(now.subtract(const Duration(days: 1)))}'
            '&to=${iso(now.add(const Duration(days: 1)))}',
      );

      expect((body['orders'] as Map)['total'], 1);
      expect((body['orders'] as Map)['portionsSold'], 2);
    });

    test('rentang masa lalu → nol, stok tetap', () async {
      await placeOrder();
      final old = DateTime.utc(2020, 1, 10);

      final body = await stats(
        '/merchants/me/stats',
        query: 'from=${iso(old)}'
            '&to=${iso(old.add(const Duration(days: 2)))}',
      );

      expect((body['orders'] as Map)['total'], 0);
      expect((body['orders'] as Map)['revenue'], 0);
      expect((body['foods'] as Map)['total'], 1);
    });
  });
}
